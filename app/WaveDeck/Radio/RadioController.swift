// RADIO CONTROL LAYER — public interface
//
// The radio as the GUI sees it: methods to control it, a RigState that says what
// it is doing, scope sweeps, and received audio. It reaches the radio only through
// a RadioLink (transport) and CIVCodec (bytes <-> meaning).
//
// Threading: everything here, including callbacks, runs on the main thread (@MainActor).
//
// Transmit safeguards (all here, so every GUI gets them):
//   - PTT is released after profile.maxTransmitSeconds,
//   - PTT off is sent before any disconnect, and when the link fails,
//   - PTT off is sent twice, in case the first is lost on Wi-Fi.
//
// To add a feature:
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

    /// Sample rate that transmit audio (sendTransmitAudio) must use.
    var transmitSampleRate: Double { link.transmitSampleRate }

    // MARK: Private

    private let link: RadioLink
    private var radioAddress: UInt8
    private let parser = CIVFrameParser()
    private let scopeAssembler = ScopeAssembler()
    private let queue: CommandQueue
    private let bandMemory: BandMemory

    private var pollTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?
    private var pollCount = 0
    private let scopeSettingsEveryNthPoll = 5

    /// When each level was last changed here; polled values are ignored briefly
    /// afterwards so a slider being dragged does not jump back.
    private var levelChangedAt: [Level: Date] = [:]
    private var scopeChangedAt = Date.distantPast
    private var functionChangedAt: [RadioFunction: Date] = [:]
    private var ritChangedAt = Date.distantPast
    private var dataChangedAt = Date.distantPast
    private var repeaterChangedAt = Date.distantPast
    /// When the app last changed the frequency. Reports from the radio are ignored for a
    /// moment after that: while a key is held, replies to earlier steps (and the radio's
    /// own change reports) arrive late, and applying them made the next step start from an
    /// old frequency, so the display jumped back and forth.
    private var frequencyChangedAt = Date.distantPast
    private let frequencySettleTime = 0.8
    private var transmitChangedAt = Date.distantPast
    private let settleTime = 1.5
    /// True while the transmitter is keyed by this app (not by the radio's own PTT).
    private var keyedByApp = false

    private var scopeWatchdog: Task<Void, Never>?
    private var scopeWanted = false
    private var lastSweep = Date.distantPast

    private var transmitLimitTask: Task<Void, Never>?
    /// PTT off scheduled at the end of an over, after the last audio has been sent.
    private var pendingRelease: Task<Void, Never>?
    /// How long PTT is held after the end of an over: the link's 80 ms audio reserve
    /// plus a packet in flight, so that the end of the last word is not cut off.
    private static let releaseTailNanoseconds: UInt64 = 150_000_000

    init(link: RadioLink, profile: RigProfile = .ic705) {
        self.link = link
        self.profile = profile
        self.radioAddress = profile.defaultCIVAddress
        self.queue = CommandQueue(timeout: profile.commandTimeout)
        self.bandMemory = BandMemory(model: profile.modelName)

        queue.transmit = { [weak self] command in self?.sendNow(command) }
        queue.onFinished = { [weak self] command, reply in self?.commandFinished(command, reply: reply) }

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
        if state.transmitting || pendingRelease != nil { stopTransmit(reason: nil) }
        if scopeWanted { sendNow(.scopeDataOutput(on: false)) }
        stopTasks()
        link.disconnect()
    }

    // MARK: Frequency and mode

    /// Reads frequency, mode, levels and transmit state now (also every profile.pollInterval).
    func refresh() {
        queue.enqueue(.readFrequency)
        queue.enqueue(.readMode)
        for level in Level.allCases {
            queue.enqueue(.readLevel(level))
        }
        queue.enqueue(.readTransmit)
    }

    func setFrequency(_ hz: Int) {
        guard hz > 0 else { return }
        state.frequencyHz = hz                      // show it at once; the read confirms it
        state.band = profile.band(containing: hz)
        frequencyChangedAt = Date()
        queue.enqueue(.setFrequency(hz: hz))
        queue.enqueue(.readFrequency)
    }

    /// Moves `steps` steps of `stepHz` (negative = down), snapping to the step grid
    /// like the radio's tuning dial: 14.074 350 + 1 kHz -> 14.075 000.
    func tune(steps: Int, stepHz: Int) {
        guard let current = state.frequencyHz, stepHz > 0, steps != 0 else { return }
        setFrequency(Self.snappedFrequency(from: current, steps: steps, stepHz: stepHz))
    }

    nonisolated static func snappedFrequency(from hz: Int, steps: Int, stepHz: Int) -> Int {
        guard stepHz > 0 else { return hz }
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
        queue.enqueue(.readDataMode)                // changing mode can turn DATA off
    }

    /// Next (+1) or previous (-1) mode in the profile's list.
    func stepMode(_ direction: Int) {
        let modes = profile.modes
        guard !modes.isEmpty else { return }
        let index = state.mode.flatMap { modes.firstIndex(of: $0) } ?? 0
        setMode(modes[(index + direction + modes.count) % modes.count])
    }

    /// Selects FIL1...FIL3 for the current mode.
    func setFilter(_ filter: Int) {
        guard let mode = state.mode else { return }
        state.filter = filter                       // show it at once; the read confirms it
        queue.enqueue(.setMode(mode, filter: filter))
        queue.enqueue(.readMode)
    }

    /// Next filter, wrapping FIL3 -> FIL1.
    func stepFilter() {
        let filters = profile.filters
        guard !filters.isEmpty else { return }
        let index = state.filter.flatMap { filters.firstIndex(of: $0) } ?? -1
        setFilter(filters[(index + 1) % filters.count])
    }

    // MARK: Levels

    /// Sets AF gain, RF gain, squelch or RF power (0...255).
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
        refreshScopeSettings()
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

    // MARK: Receiver functions

    /// Reads preamp, attenuator, AGC, NB, NR, RIT and DATA (also every other poll).
    func refreshReceiverFunctions() {
        for function in RadioFunction.allCases where !Self.repeaterFunctions.contains(function) {
            queue.enqueue(.readFunction(function))
        }
        queue.enqueue(.readRITOffset)
        queue.enqueue(.readDataMode)
    }

    func setFunction(_ function: RadioFunction, value: UInt8) {
        state.functions[function] = value           // show it at once; the read confirms it
        functionChangedAt[function] = Date()
        queue.enqueue(.setFunction(function, value: value))
        queue.enqueue(.readFunction(function))
    }

    /// NB, NR, RIT: off <-> on. Attenuator: off <-> the profile's attenuation.
    func toggleFunction(_ function: RadioFunction) {
        let onValue: UInt8 = function == .attenuator ? profile.attenuatorValue : 0x01
        setFunction(function, value: state.isOn(function) ? 0x00 : onValue)
    }

    /// OFF -> P.AMP1 -> P.AMP2 -> OFF (the radio refuses levels a band does not have).
    func cyclePreamp() {
        let levels = profile.preampLevels
        guard !levels.isEmpty else { return }
        let index = levels.firstIndex(of: state.functions[.preamp] ?? 0) ?? 0
        setFunction(.preamp, value: levels[(index + 1) % levels.count])
    }

    /// FAST -> MID -> SLOW -> FAST.
    func cycleAGC() {
        let all = AGCSpeed.allCases
        let index = state.agc.flatMap { all.firstIndex(of: $0) } ?? -1
        setFunction(.agc, value: all[(index + 1) % all.count].rawValue)
    }

    func setRITOffset(_ hz: Int) {
        let limited = max(-profile.ritLimitHz, min(profile.ritLimitHz, hz))
        state.ritOffsetHz = limited
        ritChangedAt = Date()
        queue.enqueue(.setRITOffset(hz: limited))
        queue.enqueue(.readRITOffset)
    }

    /// RIT offset up (+1) or down (-1) by the profile's RIT step.
    func adjustRIT(steps: Int) {
        setRITOffset((state.ritOffsetHz ?? 0) + steps * profile.ritStepHz)
    }

    func setDataMode(_ on: Bool) {
        state.dataMode = on
        dataChangedAt = Date()
        queue.enqueue(.setDataMode(on: on, filter: state.filter ?? 1))
        queue.enqueue(.readDataMode)
        queue.enqueue(.readMode)
    }

    // MARK: Repeater (FM / DV)

    /// Read with the repeater settings rather than every other poll.
    private static let repeaterFunctions: [RadioFunction] = [.repeaterTone, .toneSquelch]

    /// Reads shift, offset and tone (also every third poll while in FM or DV).
    func refreshRepeater() {
        for function in Self.repeaterFunctions { queue.enqueue(.readFunction(function)) }
        queue.enqueue(.readDuplex)
        queue.enqueue(.readDuplexOffset)
        queue.enqueue(.readToneFrequency)
    }

    func setDuplex(_ duplex: Duplex) {
        state.duplex = duplex
        repeaterChangedAt = Date()
        queue.enqueue(.setDuplex(duplex))
        queue.enqueue(.readDuplex)
    }

    /// SIMP -> DUP− -> DUP+ -> SIMP.
    func cycleDuplex() {
        let choices = Duplex.choices
        let index = state.duplex.flatMap { choices.firstIndex(of: $0) } ?? -1
        setDuplex(choices[(index + 1) % choices.count])
    }

    func setDuplexOffset(_ hz: Int) {
        state.duplexOffsetHz = hz
        repeaterChangedAt = Date()
        queue.enqueue(.setDuplexOffset(hz: hz))
        queue.enqueue(.readDuplexOffset)
    }

    func setToneFrequency(tenths: Int) {
        state.toneTenths = tenths
        repeaterChangedAt = Date()
        queue.enqueue(.setToneFrequency(tenths: tenths))
        queue.enqueue(.readToneFrequency)
    }

    /// Reads radio settings that matter for transmitting from the app.
    func refreshTransmitSettings() {
        queue.enqueue(.readModInput(dataMode: false))
        queue.enqueue(.readModInput(dataMode: true))
    }

    /// Makes the radio take transmit audio from Wi-Fi in both voice and data modes.
    func useWLANAudio() {
        queue.enqueue(.setModInput(dataMode: false, .wlan))
        queue.enqueue(.setModInput(dataMode: true, .wlan))
        refreshTransmitSettings()
    }

    func refreshScopeSettings() {
        queue.enqueue(.readScopeMode)
        queue.enqueue(.readScopeSpan)
        queue.enqueue(.readScopeRef)
        queue.enqueue(.readScopeSpeed)
    }

    func setScopeMode(_ mode: ScopeMode) {
        state.scope.mode = mode
        scopeChangedAt = Date()
        queue.enqueue(.setScopeMode(mode))
        queue.enqueue(.readScopeMode)
    }

    /// Switches between centre and fixed mode.
    func toggleScopeMode() {
        setScopeMode(state.scope.mode == .center ? .fixed : .center)
    }

    /// Centre-mode half-span in Hz (one of profile.scopeHalfSpans).
    func setScopeSpan(_ halfSpanHz: Int) {
        state.scope.halfSpanHz = halfSpanHz
        scopeChangedAt = Date()
        queue.enqueue(.setScopeSpan(halfSpanHz: halfSpanHz))
        queue.enqueue(.readScopeSpan)
    }

    /// Next wider (+1) or narrower (-1) span.
    func stepScopeSpan(_ direction: Int) {
        let spans = profile.scopeHalfSpans
        guard !spans.isEmpty else { return }
        let current = state.scope.halfSpanHz ?? spans[spans.count / 2]
        let index = spans.firstIndex { $0 >= current } ?? (spans.count - 1)
        setScopeSpan(spans[min(max(index + direction, 0), spans.count - 1)])
    }

    /// Reference level in dB, limited to profile.scopeRefRange and rounded to its step.
    func setScopeRef(_ dB: Double) {
        let step = profile.scopeRefStep
        let clamped = min(max(dB, profile.scopeRefRange.lowerBound), profile.scopeRefRange.upperBound)
        let value = (clamped / step).rounded() * step
        state.scope.refDB = value
        scopeChangedAt = Date()
        queue.enqueue(.setScopeRef(dB: value))
        queue.enqueue(.readScopeRef)
    }

    func adjustScopeRef(by dB: Double) {
        setScopeRef((state.scope.refDB ?? 0) + dB)
    }

    func setScopeSpeed(_ speed: ScopeSpeed) {
        state.scope.speed = speed
        scopeChangedAt = Date()
        queue.enqueue(.setScopeSpeed(speed))
        queue.enqueue(.readScopeSpeed)
    }

    private func requestScopeData() {
        queue.enqueue(.scope(on: true))
        queue.enqueue(.scopeDataOutput(on: true))
    }

    // MARK: Transmit

    /// Keys the transmitter. Released by stopTransmit, the time limit, or a lost connection.
    func startTransmit() {
        guard state.isConnected, !state.transmitting else { return }
        pendingRelease?.cancel()            // keyed again during the tail of the last over
        pendingRelease = nil
        keyedByApp = true
        state.transmitting = true
        state.transmitStopReason = nil
        state.transmitMeters = .init()
        transmitChangedAt = Date()
        // Ahead of queued reads, and through the queue so the radio's OK / NG reply is seen.
        queue.enqueueFirst(.setTransmit(true))
        logTransmit("[PTT] on: sending \(hex(CIVCodec.encode(.setTransmit(true), to: radioAddress, from: profile.controllerAddress)))")

        transmitLimitTask?.cancel()
        let limit = profile.maxTransmitSeconds
        transmitLimitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(limit * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stopTransmit(reason: "Transmit stopped: \(Int(limit / 60))-minute limit reached")
        }
    }

    /// Releases the transmitter. `reason` is shown if it stopped on its own.
    /// End of an over (PTT released): the display returns to receive at once, but the radio
    /// is released only after the audio still held by the link has been sent.
    /// Safety stops use stopTransmit(reason:), which releases the radio immediately.
    func endOver() {
        guard state.transmitting else { return }
        transmitLimitTask?.cancel()
        transmitLimitTask = nil
        keyedByApp = false
        state.transmitting = false
        transmitChangedAt = Date()
        queue.cancelWaiting(like: .setTransmit(true))   // never key after release
        pendingRelease?.cancel()
        pendingRelease = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.releaseTailNanoseconds)
            guard !Task.isCancelled, let self else { return }
            self.pendingRelease = nil
            guard !self.keyedByApp else { return }       // keyed again meanwhile
            self.releaseRadio()
        }
    }

    func stopTransmit(reason: String? = nil) {
        let releasePending = pendingRelease != nil
        pendingRelease?.cancel()
        pendingRelease = nil
        transmitLimitTask?.cancel()
        transmitLimitTask = nil
        keyedByApp = false
        let wasTransmitting = state.transmitting || releasePending
        state.transmitting = false
        transmitChangedAt = Date()
        if let reason { state.transmitStopReason = reason }
        queue.cancelWaiting(like: .setTransmit(true))   // never key after release
        guard wasTransmitting || reason != nil else { return }
        releaseRadio()
    }

    /// Sends PTT off, and again shortly in case the first was lost (unless keyed again meanwhile).
    private func releaseRadio() {
        logTransmit("[PTT] off")
        sendNow(.setTransmit(false))
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard let self, !self.state.transmitting, !self.keyedByApp else { return }
            self.sendNow(.setTransmit(false))
        }
    }

    /// Microphone audio while transmitting, mono samples at transmitSampleRate.
    func sendTransmitAudio(_ block: AudioBlock) {
        guard state.transmitting else { return }
        link.sendAudio(LinkAudio(samples: block.samples, sampleRate: block.sampleRate))
    }

    // MARK: Any command

    /// Queues any command, e.g. send(.raw([0x1A, 0x05, ...])).
    func send(_ command: RadioCommand) {
        queue.enqueue(command)
    }

    // MARK: Link events

    private func linkChanged(_ s: LinkState) {
        switch s {
        case .idle:
            reset(error: nil)
        case .failed(let reason):
            if state.transmitting {
                sendNow(.setTransmit(false))        // best effort; the link may already be gone
                state.transmitStopReason = "Transmit stopped: connection lost"
            }
            reset(error: reason)
        case .connecting(let step):
            state.connection = .connecting(step: step)
        case .connected(let name, let address):
            radioAddress = address != 0 ? address : profile.defaultCIVAddress
            state.radioName = name.isEmpty ? profile.modelName : name
            state.connection = .connected
            refresh()
            refreshReceiverFunctions()
            refreshTransmitSettings()
            pollTask = repeatEvery(profile.pollInterval) { $0.poll() }
            meterTask = repeatEvery(profile.meterInterval) { $0.readMeters() }
        }
    }

    private func poll() {
        refresh()
        pollCount += 1
        if pollCount % 2 == 0 { refreshReceiverFunctions() }
        if pollCount % 3 == 0 && state.usesRepeater { refreshRepeater() }
        if pollCount % scopeSettingsEveryNthPoll == 0 {
            refreshScopeSettings()
            refreshTransmitSettings()
        }
    }

    /// S-meter while receiving; power, SWR and ALC while transmitting.
    private func readMeters() {
        if state.transmitting {
            queue.enqueue(.readMeter(.power))
            queue.enqueue(.readMeter(.swr))
            queue.enqueue(.readMeter(.alc))
        } else {
            queue.enqueue(.readMeter(.s))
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
            // Stale while the app is changing the frequency (see frequencyChangedAt).
            if Date().timeIntervalSince(frequencyChangedAt) < frequencySettleTime { break }
            state.frequencyHz = hz
            state.band = profile.band(containing: hz)
        case .mode(let mode, let filter):
            let enteredRepeaterMode = !state.usesRepeater && (mode == .fm || mode == .dv)
            state.mode = mode
            state.filter = filter
            if enteredRepeaterMode { refreshRepeater() }
        case .level(let level, let value):
            if recentlyChanged(levelChangedAt[level]) { break }
            state.levels[level] = value
        case .meter(let meter, let raw):
            apply(meter: meter, raw: raw)
        case .transmitting(let on):
            if keyedByApp || on { logTransmit("[PTT] radio reports \(on ? "TRANSMIT" : "receive")") }
            // Follow the radio (e.g. its own PTT or time-out), except just after we changed it.
            if !recentlyChanged(transmitChangedAt) && on != state.transmitting {
                if state.transmitting && !on && keyedByApp {
                    // We keyed the radio but it reports receive: it refused, or its own
                    // time-out timer stopped it. Release cleanly and say so.
                    state.transmitStopReason = "The radio is not transmitting (it refused the PTT command, or its own timer stopped it)"
                    sendNow(.setTransmit(false))     // make sure it is not left keyed without audio
                }
                state.transmitting = on
                if !on { transmitLimitTask?.cancel(); keyedByApp = false }
            }
        case .function(let function, let value):
            if !recentlyChanged(functionChangedAt[function]) { state.functions[function] = value }
        case .ritOffset(let hz):
            if !recentlyChanged(ritChangedAt) { state.ritOffsetHz = hz }
        case .dataMode(let on, _):
            if !recentlyChanged(dataChangedAt) { state.dataMode = on }
        case .duplex(let duplex):
            if !recentlyChanged(repeaterChangedAt) { state.duplex = duplex }
        case .duplexOffset(let hz):
            if !recentlyChanged(repeaterChangedAt) { state.duplexOffsetHz = hz }
        case .toneFrequency(let tenths):
            if !recentlyChanged(repeaterChangedAt) { state.toneTenths = tenths }
        case .modInput(let dataMode, let source):
            if dataMode { state.dataModSource = source } else { state.voiceModSource = source }
        case .scopeMode(let mode):
            if !recentlyChanged(scopeChangedAt) { state.scope.mode = mode }
        case .scopeSpan(let halfSpanHz):
            if !recentlyChanged(scopeChangedAt) { state.scope.halfSpanHz = halfSpanHz }
        case .scopeRef(let dB):
            if !recentlyChanged(scopeChangedAt) { state.scope.refDB = dB }
        case .scopeSpeed(let speed):
            if !recentlyChanged(scopeChangedAt) { state.scope.speed = speed }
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

    private func apply(meter: Meter, raw: Int) {
        switch meter {
        case .s: state.sMeter = SMeter(raw: raw, scale: profile.sMeterScale)
        case .power: state.transmitMeters.powerWatts = profile.powerScale.value(forRaw: raw)
        case .swr: state.transmitMeters.swr = profile.swrScale.value(forRaw: raw)
        case .alc:
            state.transmitMeters.alc = profile.alcScale.value(forRaw: raw)
            // Last of the three transmit meters read each cycle: log them together.
            let m = state.transmitMeters
            logTransmit(String(format: "[TX meters] Po %.1f W, SWR %.1f, ALC %.2f",
                         m.powerWatts ?? -1, m.swr ?? -1, m.alc ?? -1))
        }
    }

    /// Reacts to the radio's answer to commands that matter (currently PTT on).
    private func commandFinished(_ command: RadioCommand, reply: CIVFrame?) {
        guard command == .setTransmit(true) else { return }
        guard let reply else {
            logTransmit("[PTT] no reply from the radio to PTT on (the status read will tell)")
            return
        }
        logTransmit("[PTT] radio replied \(hex(reply.encoded))")
        if reply.matches(CIVCode.notGood) {
            stopTransmit(reason: "The radio refused the PTT command (NG). Check it is on an amateur band and not in TX inhibit.")
        }
    }

    /// Set to true to print PTT replies and transmit meters to the console (for debugging).
    private static let logTransmitDetails = false

    private func logTransmit(_ text: @autoclosure () -> String) {
        if Self.logTransmitDetails { print(text()) }
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    // MARK: Helpers

    private func recentlyChanged(_ date: Date?) -> Bool {
        guard let date else { return false }
        return Date().timeIntervalSince(date) < settleTime
    }

    private func sendNow(_ command: RadioCommand) {
        link.sendCIV(CIVCodec.encode(command, to: radioAddress, from: profile.controllerAddress))
    }

    private func reset(error: String?) {
        stopTasks()
        state = RigState(connection: .disconnected(error: error),
                         radioName: state.radioName,
                         transmitStopReason: state.transmitStopReason)
    }

    private func stopTasks() {
        queue.reset()
        pollTask?.cancel(); pollTask = nil
        meterTask?.cancel(); meterTask = nil
        scopeWatchdog?.cancel(); scopeWatchdog = nil
        transmitLimitTask?.cancel(); transmitLimitTask = nil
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
