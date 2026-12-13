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

    private var pollTask: Task<Void, Never>?
    private var scopeWatchdog: Task<Void, Never>?
    private var scopeWanted = false
    private var lastSweep = Date.distantPast

    init(link: RadioLink, profile: RigProfile = .ic705) {
        self.link = link
        self.profile = profile
        self.radioAddress = profile.defaultCIVAddress
        self.queue = CommandQueue(timeout: profile.commandTimeout)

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

    /// Reads frequency and mode now (also done every profile.pollInterval).
    func refresh() {
        queue.enqueue(.readFrequency)
        queue.enqueue(.readMode)
    }

    func setFrequency(_ hz: Int) {
        guard hz > 0 else { return }
        state.frequencyHz = hz                      // show it at once; the read confirms it
        queue.enqueue(.setFrequency(hz: hz))
        queue.enqueue(.readFrequency)
    }

    func tune(by hz: Int) {
        guard let current = state.frequencyHz else { return }
        setFrequency(current + hz)
    }

    func setMode(_ mode: OperatingMode) {
        queue.enqueue(.setMode(mode, filter: state.filter ?? 1))
        queue.enqueue(.readMode)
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
        case .mode(let mode, let filter):
            state.mode = mode
            state.filter = filter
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
