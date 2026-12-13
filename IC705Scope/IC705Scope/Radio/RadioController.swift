// RADIO CONTROL LAYER — public interface
//
// The radio as the GUI sees it: methods to control it, a RigState that says what
// it is doing, and a stream of scope sweeps. It reaches the radio only through a
// RadioLink (transport) and CIVCodec (bytes <-> meaning).
//
// Threading: everything here, including callbacks, runs on the main thread (@MainActor).
//
// To add a feature (e.g. S-meter):
//   CIV layer:  RadioCommand case + RadioMessage case + CIVCodec encode/decode
//   here:       a RigState field, a method that enqueues the command, and a branch
//               in handle(_:) that updates the state (add it to refresh() to poll it)

import Foundation

@MainActor
final class RadioController {

    // MARK: Outputs (main thread)

    var onStateChange: ((RigState) -> Void)?
    var onScopeSweep: ((ScopeSweep) -> Void)?
    var onAudio: ((AudioBlock) -> Void)?
    /// Frames the codec does not decode yet. Handy while adding commands.
    var onOtherFrame: ((CIVFrame) -> Void)?

    private(set) var state = RigState() {
        didSet { if state != oldValue { onStateChange?(state) } }
    }

    let profile: RigProfile

    // MARK: Private

    private let link: RadioLink
    private var radioAddress: UInt8
    private let parser = CIVFrameParser()
    private let scopeAssembler = ScopeAssembler()
    private let queue: CommandQueue
    private let bandMemory: BandMemory

    private var pollTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?
    /// When each level was last changed here; polled values are ignored briefly
    /// afterwards so a slider being dragged does not jump back.
    private var levelChangedAt: [Level: Date] = [:]
    private let levelSettleTime = 1.5
    private var scopeWatchdog: Task<Void, Never>?
    private var scopeWanted = false
    private var lastSweep = Date.distantPast

    init(link: RadioLink, profile: RigProfile = .ic705) {
        self.link = link
        self.profile = profile
        self.radioAddress = profile.defaultCIVAddress
        self.queue = CommandQueue(timeout: profile.commandTimeout)
        self.bandMemory = BandMemory(model: profile.modelName)

        queue.transmit = { [weak self] command in self?.transmit(command) }

        // The link calls these on its own background queue. Hop to the main thread
        // in arrival order (DispatchQueue.main is first-in, first-out).
        link.onStateChange = { [weak self] s in
            guard let controller = self else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { controller.linkChanged(s) } }
        }
        link.onCIVData = { [weak self] bytes in
            guard let controller = self else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { controller.received(bytes) } }
        }
        link.onAudio = { [weak self] audio in
            guard let controller = self else { return }
            let block = AudioBlock(samples: audio.samples, sampleRate: audio.sampleRate)
            DispatchQueue.main.async { MainActor.assumeIsolated { controller.onAudio?(block) } }
        }
    }

    // MARK: Connection

    func connect() {
        state.connection = .connecting(step: "Connecting…")
        link.connect()
    }

    func disconnect() {
        if scopeWanted { transmit(.scopeDataOutput(on: false)) }
        stopTasks()
        link.disconnect()
    }

    // MARK: Frequency and mode

    /// Reads frequency, mode and levels now (also done every profile.pollInterval).
    func refresh() {
        queue.enqueue(.readFrequency)
        queue.enqueue(.readMode)
        for level in Level.allCases {
            queue.enqueue(.readLevel(level))
        }
    }

    func setFrequency(_ hz: Int) {
        guard hz > 0 else { return }
        state.frequencyHz = hz                      // show it at once; the read confirms it
        state.band = profile.band(containing: hz)
        queue.enqueue(.setFrequency(hz: hz))
        queue.enqueue(.readFrequency)
    }

    /// Moves `steps` steps of `stepHz` (negative = down), snapping to the step grid
    /// like the radio's tuning dial: 14.074 350 + 1 kHz -> 14.075 000.
    func tune(steps: Int, stepHz: Int) {
        guard let current = state.frequencyHz, stepHz > 0, steps != 0 else { return }
        setFrequency(Self.snappedFrequency(from: current, steps: steps, stepHz: stepHz))
    }

    static func snappedFrequency(from hz: Int, steps: Int, stepHz: Int) -> Int {
        var f = hz
        for _ in 0..<abs(steps) {
            let remainder = f % stepHz
            if steps > 0 {
                f = f - remainder + stepHz
            } else {
                f = remainder == 0 ? f - stepHz : f - remainder
            }
        }
        return max(stepHz, f)
    }

    func setMode(_ mode: OperatingMode) {
        queue.enqueue(.setMode(mode, filter: state.filter ?? 1))
        queue.enqueue(.readMode)
    }

    /// Selects FIL1...FIL3 for the current mode.
    func setFilter(_ filter: Int) {
        guard let mode = state.mode else { return }
        state.filter = filter                       // show it at once; the read confirms it
        queue.enqueue(.setMode(mode, filter: filter))
        queue.enqueue(.readMode)
    }

    // MARK: Levels

    /// Sets AF gain, RF gain or squelch (0...255).
    func setLevel(_ level: Level, to value: Int) {
        let v = min(max(value, 0), 255)
        state.levels[level] = v
        levelChangedAt[level] = Date()
        queue.enqueue(.setLevel(level, value: v))
    }

    // MARK: Bands

    /// Moves to `band`: the frequency and mode last used there, or the band's defaults.
    func selectBand(_ band: Band) {
        if let current = state.band, let hz = state.frequencyHz {
            bandMemory.remember(current, hz: hz, mode: state.mode)
        }
        let target = bandMemory.recall(band) ?? (hz: band.defaultHz, mode: band.defaultMode)
        setFrequency(target.hz)
        setMode(target.mode)
    }

    /// Moves to the next band up (+1) or down (-1) from the current frequency.
    func selectAdjacentBand(_ direction: Int) {
        guard let hz = state.frequencyHz, direction != 0 else { return }
        let bands = profile.bands.sorted { $0.lowerHz < $1.lowerHz }
        let target: Band?
        if direction > 0 {
            target = bands.first { $0.lowerHz > hz }
        } else {
            target = bands.last { $0.upperHz < hz }
        }
        if let target { selectBand(target) }
    }

    // MARK: Band scope

    /// Turns the scope on and asks the radio to stream sweeps (onScopeSweep).
    func startScope() {
        scopeWanted = true
        requestScopeData()
        lastSweep = Date()
        scopeWatchdog?.cancel()
        scopeWatchdog = repeatEvery(2) { controller in
            // If sweeps stop arriving, ask again.
            if controller.scopeWanted && Date().timeIntervalSince(controller.lastSweep) > 3 {
                controller.requestScopeData()
            }
        }
    }

    func stopScope() {
        scopeWanted = false
        scopeWatchdog?.cancel()
        scopeWatchdog = nil
        queue.enqueue(.scopeDataOutput(on: false))
    }

    private func requestScopeData() {
        queue.enqueue(.scope(on: true))
        queue.enqueue(.scopeDataOutput(on: true))
    }

    // MARK: Any command

    /// Queues any command, e.g. send(.raw([0x1C, 0x00, 0x01])).
    func send(_ command: RadioCommand) {
        queue.enqueue(command)
    }

    // MARK: Link events

    private func linkChanged(_ s: LinkState) {
        switch s {
        case .idle:
            reset(error: nil)
        case .failed(let reason):
            reset(error: reason)
        case .connecting(let step):
            state.connection = .connecting(step: step)
        case .connected(let name, let address):
            radioAddress = address != 0 ? address : profile.defaultCIVAddress
            state.radioName = name.isEmpty ? profile.modelName : name
            state.connection = .connected
            refresh()
            pollTask = repeatEvery(profile.pollInterval) { $0.refresh() }
            meterTask = repeatEvery(profile.meterInterval) { $0.queue.enqueue(.readSMeter) }
        }
    }

    private func received(_ bytes: [UInt8]) {
        for frame in parser.feed(bytes) where isFromRadio(frame) {
            queue.handle(frame)
            handle(CIVCodec.decode(frame))
        }
    }

    private func isFromRadio(_ frame: CIVFrame) -> Bool {
        frame.from == radioAddress &&
            (frame.to == profile.controllerAddress || frame.to == CIVFrame.broadcastAddress)
    }

    /// Applies one decoded message. Add new messages here.
    private func handle(_ message: RadioMessage) {
        switch message {
        case .frequency(let hz):
            state.frequencyHz = hz
            state.band = profile.band(containing: hz)
        case .mode(let mode, let filter):
            state.mode = mode
            state.filter = filter
        case .level(let level, let value):
            if let changed = levelChangedAt[level], Date().timeIntervalSince(changed) < levelSettleTime { break }
            state.levels[level] = value
        case .sMeter(let raw):
            state.sMeter = SMeter(raw: raw, calibration: profile.sMeterCalibration)
        case .scopeWave(let part):
            if let sweep = scopeAssembler.add(part) {
                lastSweep = Date()
                onScopeSweep?(sweep)
            }
        case .ok, .notGood:
            break                                   // the queue already used it
        case .other(let frame):
            onOtherFrame?(frame)
        }
    }

    // MARK: Helpers

    private func transmit(_ command: RadioCommand) {
        link.sendCIV(CIVCodec.encode(command, to: radioAddress, from: profile.controllerAddress))
    }

    private func reset(error: String?) {
        stopTasks()
        state = RigState(connection: .disconnected(error: error), radioName: state.radioName)
    }

    private func stopTasks() {
        queue.reset()
        pollTask?.cancel(); pollTask = nil
        meterTask?.cancel(); meterTask = nil
        scopeWatchdog?.cancel(); scopeWatchdog = nil
    }

    /// Runs `action` every `seconds` on the main thread until cancelled.
    private func repeatEvery(_ seconds: Double,
                             _ action: @escaping (RadioController) -> Void) -> Task<Void, Never> {
        let nanoseconds = UInt64(seconds * 1_000_000_000)
        return Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled, let self else { return }
                action(self)
            }
        }
    }
}
