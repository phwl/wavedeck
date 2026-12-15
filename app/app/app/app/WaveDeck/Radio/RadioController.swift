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
//   here:       a RigState field, a setter that calls change(_:_:update:), and a branch
//               in handle(_:) that updates the state unless recentlyChanged (add the read
//               to refresh() to poll it)

import Foundation

@MainActor
final class RadioController {

    // MARK: Outputs (main thread)

    var onStateChange: ((RigState) -> Void)?
    var onScopeSweep: ((ScopeSweep) -> Void)?
    var onAudio: ((AudioBlock) -> Void)?

    private(set) var state = RigState() {
        didSet { if state != oldValue { onStateChange?(state) } }
    }

    /// The radio's profile: the one given at start, replaced at login by the profile whose model
    /// name matches the name the radio reports, if there is one.
    private(set) var profile: RigProfile

    /// Sample rate that transmit audio (sendTransmitAudio) must use.
    var transmitSampleRate: Double { link.transmitSampleRate }

    // MARK: Private

    private let link: RadioLink
    private var radioAddress: UInt8
    private let parser = CIVFrameParser()
    private let scopeAssembler = ScopeAssembler()
    private let queue: CommandQueue
    private var bandMemory: BandMemory

    private var pollTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?
    private var pollCount = 0
    private let scopeSettingsEveryNthPoll = 5

    /// Settings the app changes. After a change, reports of that setting from the radio
    /// are ignored for a moment (see settleTime), so a slider being dragged does not jump
    /// back, and while a tuning key is held, late replies to earlier steps do not make the
    /// next step start from an old frequency.
    private enum Setting: Hashable {
        case frequency, transmit, scope, rit, data, repeater, otherVFO
        case level(Level)
        case function(RadioFunction)
    }
    private var changedAt: [Setting: Date] = [:]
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
    /// Release after a prepared clip, scheduled for when it will have been played.
    private var clipRelease: Task<Void, Never>?
    /// Audio still in flight when a clip has been sent: the link's 80 ms reserve and the
    /// radio's 150 ms transmit buffer, with a margin.
    private static let clipTailSeconds = 0.35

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
            let block = AudioBlock(samples: audio.samples, sampleRate: audio.sampleRate,
                                   lostPackets: audio.lostPackets, latePackets: audio.latePackets)
            DispatchQueue.main.async { MainActor.assumeIsolated { controller.onAudio?(block) } }
        }
    }

    // MARK: Connection

    func connect() {
        state.connection = .connecting(step: "Connecting…")
        link.connect()
    }

    func disconnect() {
        if mayBeKeyed { stopTransmit(reason: nil) }
        if scopeWanted { sendNow(.scopeDataOutput(on: false)) }
        stopTasks()
        link.disconnect()
    }

    // MARK: Frequency and mode

    /// Reads frequency, mode, levels and transmit state now (also every profile.pollInterval).
    func refresh() {
        queue.enqueue(.readFrequency)
        queue.enqueue(.readMode)
        for level in Level.main {
            queue.enqueue(.readLevel(level))
        }
        queue.enqueue(.readTransmit)
    }

    func setFrequency(_ hz: Int) {
        guard hz > 0 else { return }
        let band = profile.band(containing: hz)
        change(.frequency, .setFrequency(hz: hz), .readFrequency) {
            $0.frequencyHz = hz
            $0.band = band
        }
    }

    /// Moves `steps` steps of `stepHz` (negative = down), snapping to the step grid
    /// like the radio's tuning dial: 14.074 350 + 1 kHz -> 14.075 000.
    func tune(steps: Int, stepHz: Int) {
        guard let current = state.frequencyHz, stepHz > 0, steps != 0 else { return }
        setFrequency(Self.snappedFrequency(from: current, steps: steps, stepHz: stepHz))
    }

    nonisolated static func snappedFrequency(from hz: Int, steps: Int, stepHz: Int) -> Int {
        guard stepHz > 0, steps != 0 else { return hz }
        // Up: from the grid line at or below. Down: from the grid line at or above.
        let gridLine = steps > 0 ? hz / stepHz : (hz + stepHz - 1) / stepHz
        return max(stepHz, (gridLine + steps) * stepHz)
    }

    func setMode(_ mode: OperatingMode) {
        queue.enqueue(.setMode(mode, filter: state.filter ?? 1))
        queue.enqueue(.readMode)
        queue.enqueue(.readDataMode)                // changing mode can turn DATA off
    }

    /// Next (+1) or previous (-1) mode in the profile's list.
    func stepMode(_ direction: Int) {
        if let mode = profile.modes.cycled(after: state.mode, by: direction) { setMode(mode) }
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
        if let filter = profile.filters.cycled(after: state.filter) { setFilter(filter) }
    }

    // MARK: Levels

    /// Sets AF gain, RF gain, squelch or RF power (0...255).
    func setLevel(_ level: Level, to value: Int) {
        let v = min(max(value, 0), 255)
        change(.level(level), .setLevel(level, value: v)) { $0.levels[level] = v }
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

    // MARK: Receiver functions

    /// Reads preamp, attenuator, AGC, NB, NR, the notches, RIT and DATA (also every other poll).
    func refreshReceiverFunctions() {
        for function in RadioFunction.receiver {
            queue.enqueue(.readFunction(function))
        }
        queue.enqueue(.readRITOffset)
        queue.enqueue(.readDataMode)
    }

    /// Reads Twin PBT, the notch position and the NR and NB levels (also every fifth poll).
    func refreshReceiverDSP() {
        for level in Level.receiverDSP { queue.enqueue(.readLevel(level)) }
        queue.enqueue(.readFunction(.notchWidth))
    }

    /// Both Twin PBT controls back to the centre (no shift, full width).
    func centrePassband() {
        setLevel(.pbtInner, to: Level.centre)
        setLevel(.pbtOuter, to: Level.centre)
    }

    func setFunction(_ function: RadioFunction, value: UInt8) {
        change(.function(function), .setFunction(function, value: value), .readFunction(function)) {
            $0.functions[function] = value
        }
    }

    /// NB, NR, RIT: off <-> on. Attenuator: off <-> the profile's attenuation.
    func toggleFunction(_ function: RadioFunction) {
        let onValue: UInt8 = function == .attenuator ? profile.attenuatorValue : 0x01
        setFunction(function, value: state.isOn(function) ? 0x00 : onValue)
    }

    /// OFF -> P.AMP1 -> P.AMP2 -> OFF on HF and 6 m; OFF -> on -> OFF on 2 m and 70 cm, where the
    /// radio has one preamp (asking it for P.AMP2 there left the display out of step).
    func cyclePreamp() {
        if let level = profile.nextPreamp(after: state.functions[.preamp] ?? 0, atHz: state.frequencyHz) {
            setFunction(.preamp, value: level)
        }
    }

    /// FAST -> MID -> SLOW -> FAST.
    func cycleAGC() {
        if let speed = Array(AGCSpeed.allCases).cycled(after: state.agc) { setFunction(.agc, value: speed.rawValue) }
    }

    func setRITOffset(_ hz: Int) {
        let limited = max(-profile.ritLimitHz, min(profile.ritLimitHz, hz))
        change(.rit, .setRITOffset(hz: limited), .readRITOffset) { $0.ritOffsetHz = limited }
    }

    /// RIT offset up (+1) or down (-1) by the profile's RIT step.
    func adjustRIT(steps: Int) {
        setRITOffset((state.ritOffsetHz ?? 0) + steps * profile.ritStepHz)
    }

    func setDataMode(_ on: Bool) {
        change(.data, .setDataMode(on: on, filter: state.filter ?? 1), .readDataMode, .readMode) { $0.dataMode = on }
    }

    // MARK: Repeater (FM / DV)

    /// Read with the repeater settings rather than every other poll.
    private static let repeaterFunctions = RadioFunction.repeater

    /// Reads shift, offset and tone (also every third poll while in FM or DV).
    func refreshRepeater() {
        for function in Self.repeaterFunctions { queue.enqueue(.readFunction(function)) }
        queue.enqueue(.readDuplex)
        queue.enqueue(.readDuplexOffset)
        queue.enqueue(.readToneFrequency)
    }

    func setDuplex(_ duplex: Duplex) {
        change(.repeater, .setDuplex(duplex), .readDuplex) { $0.duplex = duplex }
    }

    /// SIMP -> DUP− -> DUP+ -> SIMP.
    func cycleDuplex() {
        if let duplex = Duplex.choices.cycled(after: state.duplex) { setDuplex(duplex) }
    }

    func setDuplexOffset(_ hz: Int) {
        change(.repeater, .setDuplexOffset(hz: hz), .readDuplexOffset) { $0.duplexOffsetHz = hz }
    }

    func setToneFrequency(tenths: Int) {
        change(.repeater, .setToneFrequency(tenths: tenths), .readToneFrequency) { $0.toneTenths = tenths }
    }

    /// Reads radio settings that matter for transmitting from the app.
    func refreshTransmitSettings() {
        queue.enqueue(.readMenu(profile.voiceModInputItem))
        queue.enqueue(.readMenu(profile.dataModInputItem))
        for function in RadioFunction.transmitAudio { queue.enqueue(.readFunction(function)) }
        for level in Level.transmitAudio { queue.enqueue(.readLevel(level)) }
    }

    // MARK: CW

    /// Sends `text` as CW (the radio keys it with break-in on). Characters the radio does not
    /// accept are dropped; long text goes in pieces of 30. Returns the characters sent.
    @discardableResult
    func sendCW(_ text: String) -> Int {
        let chunks = CWText.chunks(text)
        for chunk in chunks { queue.enqueue(.sendCW(chunk)) }
        return chunks.reduce(0) { $0 + $1.count }
    }

    /// Stops sending at once, including text not yet passed to the radio.
    func stopCW() {
        queue.cancelWaiting { if case .sendCW = $0 { return true } else { return false } }
        queue.enqueueFirst(.stopCW)
    }

    // MARK: VFOs and split

    /// Reads split and the other VFO's frequency (also every other poll).
    func refreshVFO() {
        queue.enqueue(.readDuplex)
        queue.enqueue(.readUnselectedVFOFrequency)
    }

    func selectVFO(_ vfo: VFO) {
        state.vfo = vfo
        state.memoryMode = false
        queue.enqueue(.selectVFO(vfo))
        readAfterVFOChange()
    }

    /// A = B: the other VFO takes this one's frequency and mode.
    func equalizeVFOs() {
        queue.enqueue(.equalizeVFOs)
        readAfterVFOChange()
    }

    /// A <-> B: the two VFOs swap contents.
    func exchangeVFOs() {
        queue.enqueue(.exchangeVFOs)
        readAfterVFOChange()
    }

    func setSplit(_ on: Bool) {
        change(.repeater, .setDuplex(on ? .splitOn : .splitOff), .readDuplex) { $0.duplex = on ? .splitOn : .splitOff }
    }

    /// Sets the other VFO (the transmit frequency in split).
    func setOtherVFOFrequency(_ hz: Int) {
        guard hz > 0 else { return }
        change(.otherVFO, .setUnselectedVFOFrequency(hz: hz), .readUnselectedVFOFrequency) { $0.otherVFOHz = hz }
    }

    /// Split, transmitting `offsetHz` above (or below, if negative) the receive frequency:
    /// "up 1", "up 5" for DX pile-ups.
    func splitUp(_ offsetHz: Int) {
        guard let hz = state.frequencyHz else { return }
        setOtherVFOFrequency(hz + offsetHz)
        setSplit(true)
    }

    private func readAfterVFOChange() {
        queue.enqueue(.readFrequency)
        queue.enqueue(.readMode)
        queue.enqueue(.readDataMode)
        refreshVFO()
    }

    // MARK: Memories

    /// Reads every channel of `group` into state.memories (one command a channel).
    func readMemories(group: Int) {
        guard profile.memoryChannelCount > 0 else { return }
        if group != state.memoryGroup { state.memories = [:] }
        state.memoryGroup = group
        for channel in 0..<profile.memoryChannelCount {
            queue.enqueue(.readMemory(group: group, channel: channel))
        }
    }

    /// Switches the radio to memory mode on `channel` of `group`.
    func recallMemory(group: Int, channel: Int) {
        queue.enqueue(.selectMemoryGroup(group))
        queue.enqueue(.selectMemoryChannel(channel))
        state.memoryMode = true
        state.memoryChannel = channel
        queue.enqueue(.readFrequency)
        queue.enqueue(.readMode)
    }

    /// Back to VFO mode.
    func leaveMemoryMode() {
        queue.enqueue(.vfoMode)
        state.memoryMode = false
        readAfterVFOChange()
    }

    /// Writes the VFO's frequency and mode to `channel` of `group`: the channel is selected
    /// (which enters memory mode), the radio returns to VFO mode, then writes (09).
    /// Not yet tried on a radio; see the manual.
    func storeMemory(group: Int, channel: Int) {
        guard !state.memoryMode else { return }
        queue.enqueue(.selectMemoryGroup(group))
        queue.enqueue(.selectMemoryChannel(channel))
        queue.enqueue(.vfoMode)
        queue.enqueue(.writeMemory)
        queue.enqueue(.readMemory(group: group, channel: channel))
        readAfterVFOChange()
    }

    // MARK: Band stacking registers

    /// Reads the three band stacking registers of `band` (on radios with band codes).
    func readBandStack(_ band: Band) {
        guard let code = profile.bandStackCodes[band.name] else { return }
        if state.bandStackCode != code { state.bandStack = [:] }
        state.bandStackCode = code
        for register in 1...3 { queue.enqueue(.readBandStack(bandCode: code, register: register)) }
    }

    /// Tunes to a band stacking register's frequency, mode, filter and DATA setting.
    func recall(_ entry: BandStackEntry) {
        setFrequency(entry.frequencyHz)
        queue.enqueue(.setMode(entry.mode, filter: max(1, min(entry.filter, 3))))
        queue.enqueue(.setDataMode(on: entry.dataMode, filter: max(1, min(entry.filter, 3))))
        queue.enqueue(.readMode)
        queue.enqueue(.readDataMode)
    }

    // MARK: GPS

    /// Reads the radio's GPS position (also every tenth poll on radios with GPS).
    func readPosition() {
        if profile.hasGPS { queue.enqueue(.readPosition) }
    }

    /// Makes the radio take transmit audio from the network (WLAN on the IC-705) in both voice
    /// and data modes.
    func useNetworkAudio() {
        let value = profile.networkModSource.value
        queue.enqueue(.setMenu(profile.voiceModInputItem, value: value))
        queue.enqueue(.setMenu(profile.dataModInputItem, value: value))
        refreshTransmitSettings()
    }

    /// First guess at login, from the name the radio reports (which the owner may have changed)
    /// or else its CI-V address. The transceiver ID read next settles it.
    private func selectProfile(forRadioName name: String, address: UInt8) {
        let match = RigProfile.matching(radioName: name)
            ?? RigProfile.all.first { address != 0 && $0.defaultCIVAddress == address }
        if let match {
            use(match)
        } else {
            state.profileMatched = false
            state.detectedModel = ""
        }
        state.profileName = profile.modelName
    }

    /// The radio's transceiver ID (CI-V 19 00) names its model whatever its settings are.
    private func selectProfile(forTransceiverID id: UInt8) {
        if let match = RigProfile.all.first(where: { $0.defaultCIVAddress == id }) {
            use(match)
        } else {
            state.profileMatched = false
            state.detectedModel = String(format: "ID %02X", id)
            print("[Radio] No profile for transceiver ID \(String(format: "%02X", id)): "
                  + "using the \(profile.modelName) profile, untested")
        }
        state.profileName = profile.modelName
    }

    private func use(_ match: RigProfile) {
        if match.modelName != profile.modelName {
            print("[Radio] Detected \(match.modelName)")
            profile = match
            bandMemory = BandMemory(model: match.modelName)
            state.band = state.frequencyHz.flatMap { profile.band(containing: $0) }
            refreshTransmitSettings()                       // the MOD Input items differ by model
            if state.isConnected { prepareBands() }
        }
        state.profileMatched = true
        state.detectedModel = match.modelName
    }

    // MARK: Main and sub bands (IC-9700)

    /// The IC-9700 transmits only on its main band, and the commands WaveDeck uses act on the
    /// selected band, so the main band and its scope are selected at login.
    private func prepareBands() {
        guard profile.hasSubBand else { return }
        queue.enqueue(.selectMainBand)
        queue.enqueue(.selectMainScope)
        readBandState()
    }

    /// Which band is selected, and whether satellite mode is on.
    private func readBandState() {
        if profile.hasSubBand { queue.enqueue(.readBandSelection) }
        if profile.hasSatelliteMode { queue.enqueue(.readSatelliteMode) }
    }

    /// Selects the main band again after the sub band was chosen on the radio.
    func selectMainBand() {
        guard profile.hasSubBand else { return }
        queue.enqueue(.selectMainBand)
        queue.enqueue(.selectMainScope)
        queue.enqueue(.readBandSelection)
        refresh()
    }

    func refreshScopeSettings() {
        queue.enqueue(.readScopeMode)
        queue.enqueue(.readScopeSpan)
        queue.enqueue(.readScopeRef)
        queue.enqueue(.readScopeSpeed)
    }

    func setScopeMode(_ mode: ScopeMode) {
        change(.scope, .setScopeMode(mode), .readScopeMode) { $0.scope.mode = mode }
    }

    /// Switches between centre and fixed mode.
    func toggleScopeMode() {
        setScopeMode(state.scope.mode == .center ? .fixed : .center)
    }

    /// Centre-mode half-span in Hz (one of profile.scopeHalfSpans).
    func setScopeSpan(_ halfSpanHz: Int) {
        change(.scope, .setScopeSpan(halfSpanHz: halfSpanHz), .readScopeSpan) { $0.scope.halfSpanHz = halfSpanHz }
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
        change(.scope, .setScopeRef(dB: value), .readScopeRef) { $0.scope.refDB = value }
    }

    func adjustScopeRef(by dB: Double) {
        setScopeRef((state.scope.refDB ?? 0) + dB)
    }

    func setScopeSpeed(_ speed: ScopeSpeed) {
        change(.scope, .setScopeSpeed(speed), .readScopeSpeed) { $0.scope.speed = speed }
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
        changedAt[.transmit] = Date()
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

    /// End of an over (PTT released): the display returns to receive at once, but the radio
    /// is released only after the audio still held by the link has been sent.
    /// Safety stops use stopTransmit(reason:), which releases the radio immediately.
    func endOver() {
        guard state.transmitting else { return }
        endKeying()
        pendingRelease = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.releaseTailNanoseconds)
            guard !Task.isCancelled, let self else { return }
            self.pendingRelease = nil
            guard !self.keyedByApp else { return }       // keyed again meanwhile
            self.releaseRadio()
        }
    }

    /// Releases the transmitter at once. `reason` is shown if it stopped on its own.
    func stopTransmit(reason: String? = nil) {
        let wasKeyed = endKeying()
        if let reason { state.transmitStopReason = reason }
        if wasKeyed || reason != nil { releaseRadio() }
    }

    /// The radio may still be keyed: transmitting, or waiting for the release at the end of an over.
    private var mayBeKeyed: Bool { state.transmitting || pendingRelease != nil }

    /// Shows receive and stops everything that could key or hold the radio (time limit,
    /// pending release, a queued PTT on). Returns whether the radio may still be keyed.
    @discardableResult
    private func endKeying() -> Bool {
        let wasKeyed = mayBeKeyed
        pendingRelease?.cancel()
        pendingRelease = nil
        clipRelease?.cancel()
        clipRelease = nil
        transmitLimitTask?.cancel()
        transmitLimitTask = nil
        keyedByApp = false
        state.transmitting = false
        changedAt[.transmit] = Date()
        queue.cancelWaiting(like: .setTransmit(true))   // never key after release
        return wasKeyed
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

    /// Transmits prepared audio (a packet, say): keys the radio, sends the whole clip, and
    /// releases the radio once it has been played. Returns the seconds until the release,
    /// or nil if the radio cannot transmit now. The usual safeguards apply throughout.
    @discardableResult
    func transmitClip(_ samples: [Float]) -> Double? {
        guard state.isConnected, !mayBeKeyed, !samples.isEmpty else { return nil }
        startTransmit()
        link.sendAudio(LinkAudio(samples: samples, sampleRate: transmitSampleRate, live: false))
        let seconds = Double(samples.count) / transmitSampleRate + Self.clipTailSeconds
        clipRelease = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stopTransmit()
        }
        return seconds
    }

    /// Microphone audio while transmitting, mono samples at transmitSampleRate.
    func sendTransmitAudio(_ block: AudioBlock) {
        guard state.transmitting else { return }
        link.sendAudio(LinkAudio(samples: block.samples, sampleRate: block.sampleRate))
    }

    // MARK: Link events

    private func linkChanged(_ s: LinkState) {
        switch s {
        case .idle:
            reset(error: nil)
        case .failed(let reason):
            if mayBeKeyed {
                // Best effort: the link may already be gone.
                stopTransmit(reason: "Transmit stopped: connection lost")
            }
            reset(error: reason)
        case .connecting(let step):
            state.connection = .connecting(step: step)
        case .connected(let name, let address):
            selectProfile(forRadioName: name, address: address)
            radioAddress = address != 0 ? address : profile.defaultCIVAddress
            queue.enqueue(.readTransceiverID)                 // the firmest identification
            state.radioName = name.isEmpty ? profile.modelName : name
            state.connection = .connected
            prepareBands()
            refresh()
            refreshReceiverFunctions()
            refreshReceiverDSP()
            refreshVFO()
            refreshTransmitSettings()
            readPosition()
            pollTask = repeatEvery(profile.pollInterval) { $0.poll() }
            meterTask = repeatEvery(profile.meterInterval) { $0.readMeters() }
        }
    }

    private func poll() {
        refresh()
        pollCount += 1
        if profile.supplyVoltageScale != nil { queue.enqueue(.readMeter(.supplyVoltage)) }
        if profile.supplyCurrentScale != nil { queue.enqueue(.readMeter(.supplyCurrent)) }
        if pollCount % 2 == 0 {
            refreshReceiverFunctions()
            refreshVFO()
            readBandState()
        }
        if pollCount % 10 == 0 { readPosition() }
        if pollCount % 3 == 0 && state.usesRepeater { refreshRepeater() }
        if pollCount % scopeSettingsEveryNthPoll == 0 {
            refreshScopeSettings()
            refreshTransmitSettings()
            refreshReceiverDSP()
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
            if recentlyChanged(.frequency) { break }
            state.frequencyHz = hz
            state.band = profile.band(containing: hz)
        case .mode(let mode, let filter):
            let enteredRepeaterMode = !state.usesRepeater && (mode == .fm || mode == .dv)
            state.mode = mode
            state.filter = filter
            if enteredRepeaterMode { refreshRepeater() }
        case .level(let level, let value):
            if recentlyChanged(.level(level)) { break }
            state.levels[level] = value
        case .meter(let meter, let raw):
            apply(meter: meter, raw: raw)
        case .transmitting(let on):
            if keyedByApp || on { logTransmit("[PTT] radio reports \(on ? "TRANSMIT" : "receive")") }
            // Follow the radio (e.g. its own PTT or time-out), except just after we changed it.
            if !recentlyChanged(.transmit) && on != state.transmitting {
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
            if !recentlyChanged(.function(function)) { state.functions[function] = value }
        case .ritOffset(let hz):
            if !recentlyChanged(.rit) { state.ritOffsetHz = hz }
        case .dataMode(let on, _):
            if !recentlyChanged(.data) { state.dataMode = on }
        case .duplex(let duplex):
            if !recentlyChanged(.repeater) { state.duplex = duplex }
        case .duplexOffset(let hz):
            if !recentlyChanged(.repeater) { state.duplexOffsetHz = hz }
        case .toneFrequency(let tenths):
            if !recentlyChanged(.repeater) { state.toneTenths = tenths }
        case .menuSetting(let item, let value):
            if item == profile.voiceModInputItem { state.voiceModSource = ModSource(value: value) }
            if item == profile.dataModInputItem { state.dataModSource = ModSource(value: value) }
        case .scopeMode(let mode):
            if !recentlyChanged(.scope) { state.scope.mode = mode }
        case .scopeSpan(let halfSpanHz):
            if !recentlyChanged(.scope) { state.scope.halfSpanHz = halfSpanHz }
        case .scopeRef(let dB):
            if !recentlyChanged(.scope) { state.scope.refDB = dB }
        case .scopeSpeed(let speed):
            if !recentlyChanged(.scope) { state.scope.speed = speed }
        case .scopeWave(let part):
            guard part.isMainReceiver else { break }     // the IC-9700's sub scope is not shown
            if let sweep = scopeAssembler.add(part) {
                lastSweep = Date()
                onScopeSweep?(sweep)
            }
        case .unselectedVFOFrequency(let hz):
            if !recentlyChanged(.otherVFO) { state.otherVFOHz = hz }
        case .memory(let channel):
            if channel.group == state.memoryGroup { state.memories[channel.channel] = channel }
        case .bandStack(let entry):
            if entry.bandCode == state.bandStackCode { state.bandStack[entry.register] = entry }
        case .position(let position):
            state.radioPosition = position
            state.radioPositionRead = Date()
        case .transceiverID(let id):
            selectProfile(forTransceiverID: id)
        case .bandSelection(let sub):
            if sub != state.subBandSelected {
                print("[Radio] \(sub ? "Sub" : "Main") band selected on the radio")
            }
            state.subBandSelected = sub
        case .satelliteMode(let on):
            if on != state.satelliteMode { print("[Radio] Satellite mode \(on ? "on" : "off")") }
            state.satelliteMode = on
        case .ok, .notGood, .other:
            break                                   // the queue already used acknowledgements
        }
    }

    private func apply(meter: Meter, raw: Int) {
        switch meter {
        case .s: state.sMeter = SMeter(raw: raw, scale: profile.sMeterScale)
        case .power: state.transmitMeters.powerWatts = profile.powerWatts(raw: raw, atHz: state.frequencyHz)
        case .swr: state.transmitMeters.swr = profile.swrScale.value(forRaw: raw)
        case .supplyVoltage: state.supplyVolts = profile.supplyVoltageScale?.value(forRaw: raw)
        case .supplyCurrent: state.supplyAmps = profile.supplyCurrentScale?.value(forRaw: raw)
        case .alc:
            state.transmitMeters.alc = profile.alcScale.value(forRaw: raw)
            // Last of the three transmit meters read each cycle: log them together.
            let m = state.transmitMeters
            logTransmit(String(format: "[TX meters] Po %.1f W, SWR %.1f, ALC %.2f",
                         m.powerWatts ?? -1, m.swr ?? -1, m.alc ?? -1))
        }
    }

    /// Reacts to the radio's answer to commands that matter (PTT on, and the GPS position).
    private func commandFinished(_ command: RadioCommand, reply: CIVFrame?) {
        if command == .readPosition, reply == nil || reply?.matches(CIVCode.notGood) == true {
            state.radioPosition = nil                  // no GPS fix, or GPS off
            state.radioPositionRead = Date()
            return
        }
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

    /// Shows a change at once, sends it and reads it back: the read confirms it, and replies
    /// about the setting are ignored for a moment (see Setting).
    private func change(_ setting: Setting, _ commands: RadioCommand..., update: (inout RigState) -> Void) {
        update(&state)
        changedAt[setting] = Date()
        for command in commands { queue.enqueue(command) }
    }

    private func recentlyChanged(_ setting: Setting) -> Bool {
        guard let date = changedAt[setting] else { return false }
        // Tuning keys repeat quickly, so the frequency settles sooner than other settings.
        let settleTime = setting == .frequency ? 0.8 : 1.5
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
        pendingRelease?.cancel(); pendingRelease = nil
        clipRelease?.cancel(); clipRelease = nil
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
