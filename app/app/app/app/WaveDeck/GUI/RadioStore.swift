// GUI LAYER
//
// Owns the RadioController and publishes its RigState for the views.
// This is the one file where the layers are wired together:
//     RadioController(link: IcomNetworkLink(...), profile: .ic705)
// To use a different link (Bluetooth, USB) or radio, change makeController() only.
//
// Also here, because they span connections:
//   - the saved connection details (address, user ID, and the password in the Keychain),
//     and connecting automatically at launch,
//   - automatic reconnect after a dropped connection (with increasing delays),
//   - suspend/resume when the iPad app goes to the background and comes back,
//   - transmit: the enable switch, microphone capture and PTT.
//
// Feature models (ScopeModel, AudioPlayer, MicrophoneCapture, PacketModel, AudioRecorder)
// hang off this store.

import SwiftUI

@MainActor
final class RadioStore: ObservableObject {

    @Published private(set) var rig = RigState()
    /// "Reconnecting in 4 s…" while an automatic reconnect is pending.
    @Published private(set) var reconnectMessage: String?
    let scope: ScopeModel
    /// The radio's profile: the IC-705's at start, then the one matching the radio at login.
    @Published private(set) var profile: RigProfile
    /// Packet radio (TNC) receive and APRS, fed with the received audio.
    let packet = PacketModel()
    /// Recording of the received audio to WAV files.
    let recorder = AudioRecorder()

    // Connection details, kept between launches. The password is kept in the Keychain.
    @Published var host: String {
        didSet { Stored.set(host, "radioHost"); loadSavedPassword() }
    }
    @Published var username: String {
        didSet { Stored.set(username, "radioUser"); loadSavedPassword() }
    }
    @Published var password = ""
    @Published var rememberPassword: Bool {
        didSet { Stored.set(rememberPassword, "rememberPassword") }
    }
    /// Connect at launch with the saved details (needs the password to be remembered).
    @Published var autoConnect: Bool {
        didSet { Stored.set(autoConnect, "autoConnect") }
    }

    /// Received audio at 16 kHz (true, the default) or 8 kHz, from the next connection.
    /// 16 kHz sounds better and helps the packet decoder; 8 kHz halves the Wi-Fi traffic.
    @Published var highQualityAudio: Bool {
        didSet { Stored.set(highQualityAudio, "highQualityAudio") }
    }
    /// The receive sample rate to ask of the radio.
    var receiveSampleRate: Int { highQualityAudio ? 16_000 : 8_000 }
    /// Received audio packets lost on the network (filled with silence) and arriving too late to
    /// be used, since the connection was made. Shown on the Packet screen.
    @Published private(set) var receivedAudioLoss: (lost: Int, late: Int) = (0, 0)

    /// The receive sample rate of the current connection, nil when there is none.
    @Published private(set) var connectionSampleRate: Int?

    /// Tuning step in Hz, chosen by tapping a digit or with the digit-selector keys.
    @Published var stepHz: Int {
        didSet { Stored.set(stepHz, "tuningStep") }
    }

    // Audio settings, kept between launches.
    @Published var audioOn: Bool {
        didSet {
            Stored.set(audioOn, "audioOn")
            audio.isMuted = !audioOn
        }
    }
    @Published var volume: Double {
        didSet {
            Stored.set(volume, "audioVolume")
            audio.volume = Float(volume)
        }
    }

    // Transmit settings, kept between launches. Transmit is off until enabled.
    @Published var transmitEnabled: Bool {
        didSet {
            Stored.set(transmitEnabled, "transmitEnabled")
            if !transmitEnabled { stopTransmit() }
        }
    }
    /// false: hold PTT to talk. true: press once to transmit, again to stop.
    @Published var pttToggles: Bool {
        didSet { Stored.set(pttToggles, "pttToggles") }
    }
    @Published var micGain: Double {
        didSet {
            Stored.set(micGain, "micGain")
            microphone.micGain = Float(micGain)
        }
    }
    @Published private(set) var transmitMessage: String?
    /// Peak level of the audio being sent, for the meter beside the MIC slider.
    let transmitMeter = TransmitMeter()

    private var controller: RadioController?
    private let audio: AudioPlayer
    private let microphone: MicrophoneCapture

    // Reconnect
    private struct Credentials { let host: String; let username: String; let password: String }
    private var lastCredentials: Credentials?
    private var userDisconnected = false
    private var reconnectAttempt = 0
    private var reconnectTask: Task<Void, Never>?
    private var suspended = false
    private var launchConnectDone = false
    /// Only reconnect automatically once these details have worked (not after a bad password).
    private var hasConnectedOnce = false
    /// PTT is down (or toggled on); checked again after the microphone permission prompt.
    private var transmitRequested = false

    init(profile: RigProfile = .ic705) {
        self.profile = profile
        self.scope = ScopeModel(maxAmplitude: profile.scopeMaxAmplitude)
        self.audio = AudioPlayer()
        self.microphone = MicrophoneCapture()
        self.host = Stored.value("radioHost", default: "")
        self.username = Stored.value("radioUser", default: "")
        self.rememberPassword = Stored.value("rememberPassword", default: true)
        self.autoConnect = Stored.value("autoConnect", default: true)
        self.highQualityAudio = Stored.value("highQualityAudio", default: true)
        self.stepHz = Stored.value("tuningStep", default: profile.defaultTuningStep)
        self.audioOn = Stored.value("audioOn", default: true)
        self.volume = Stored.value("audioVolume", default: 0.8)
        self.transmitEnabled = Stored.value("transmitEnabled", default: false)
        self.pttToggles = Stored.value("pttToggles", default: false)
        self.micGain = Stored.value("micGain", default: 1.0)
        loadSavedPassword()
        audio.isMuted = !audioOn
        audio.volume = Float(volume)
        microphone.micGain = Float(micGain)
        microphone.onAudio = { [weak self] block in
            self?.controller?.sendTransmitAudio(block)
            self?.transmitMeter.show(block.samples)
        }
        packet.radioPosition = { [weak self] in self?.freshRadioPosition }
        packet.readRadioPosition = { [weak self] in self?.readPosition() }
        packet.transmitClip = { [weak self] make in
            self?.transmitClip(make: make) ?? .refused("Not connected to the radio.")
        }
        microphone.onError = { [weak self] message in
            self?.transmitMessage = message
            self?.stopTransmit()
        }
    }

    var isReconnectPending: Bool { reconnectTask != nil }
    var canReconnect: Bool { lastCredentials != nil }
    /// An address and a user ID have been entered.
    var hasConnectionDetails: Bool { !host.trimmed.isEmpty && !username.trimmed.isEmpty }
    /// One line for the status display, including a pending reconnect.
    var statusText: String { reconnectMessage ?? rig.statusText }

    // MARK: Connection

    /// The Connect button and its key: connects when idle, otherwise disconnects (or cancels
    /// a pending reconnect). Returns false if there are no details to connect with.
    @discardableResult
    func toggleConnection() -> Bool {
        if isReconnectPending || !rig.isDisconnected {
            disconnect()
            return true
        }
        guard hasConnectionDetails else { return false }
        connectIfIdle()
        return true
    }

    /// Connects with the entered details, saving or forgetting the password as chosen.
    func connectIfIdle() {
        guard rig.isDisconnected, hasConnectionDetails else { return }
        let h = host.trimmed, u = username.trimmed
        if rememberPassword {
            PasswordStore.save(password, host: h, username: u)
        } else {
            PasswordStore.delete(host: h, username: u)
        }
        connect(host: h, username: u, password: password)
    }

    /// Connects once at launch when "Connect automatically" is on and everything needed is saved
    /// (once per launch, so Disconnect stays disconnected).
    func connectAtLaunch() {
        guard !launchConnectDone else { return }
        launchConnectDone = true
        guard autoConnect else { return Self.log("not connecting at launch: Connect automatically is off") }
        guard rememberPassword, !password.isEmpty else {
            return Self.log("not connecting at launch: no saved password for \(host.trimmed) / \(username.trimmed)")
        }
        Self.log("connecting at launch")
        connectIfIdle()
    }

    private func loadSavedPassword() {
        guard rememberPassword,
              let saved = PasswordStore.load(host: host.trimmed, username: username.trimmed) else { return }
        password = saved
    }

    private func connect(host: String, username: String, password: String) {
        lastCredentials = Credentials(host: host, username: username, password: password)
        hasConnectedOnce = false
        reconnect()
    }

    /// Connects with the last details (new ones from connect, or after the app returns to
    /// the foreground).
    private func reconnect() {
        guard canReconnect else { return }
        userDisconnected = false
        reconnectAttempt = 0
        cancelReconnect()
        startConnection()
    }

    func disconnect() {
        userDisconnected = true
        cancelReconnect()
        stopTransmit()
        controller?.disconnect()
    }

    /// The Mac app is quitting (or its window closing): release the radio, so that it accepts a
    /// new login straight away next time (otherwise it holds the old session for a while and
    /// turns new logins away). Does nothing the second time.
    func releaseBeforeQuit() {
        guard controller != nil, !userDisconnected else { return }
        Self.log("quitting: releasing the radio")
        disconnect()
        Thread.sleep(forTimeInterval: 0.5)          // let the network queue send the release
    }

    /// The iPad app is going to the background: release the radio cleanly.
    func suspend() {
        guard controller != nil || isReconnectPending else { return }
        suspended = true
        cancelReconnect()
        stopTransmit()
        controller?.disconnect()
    }

    /// Back in the foreground: reconnect if suspend() disconnected us.
    func resume() {
        guard suspended else { return }
        suspended = false
        reconnect()
    }

    private func makeController(_ c: Credentials) -> RadioController {
        var settings = IcomNetworkLink.Settings(host: c.host, username: c.username, password: c.password)
        settings.audio.rxSampleRate = UInt32(receiveSampleRate)
        let link = IcomNetworkLink(settings: settings)
        return RadioController(link: link, profile: profile)
    }

    private func startConnection() {
        guard let credentials = lastCredentials else { return }
        Self.log("connecting to \(credentials.host) as \(credentials.username)")
        controller?.disconnect()
        let newController = makeController(credentials)

        newController.onStateChange = { [weak self, weak newController] state in
            guard let self, let newController, newController === self.controller else { return }
            self.update(state, from: newController)
        }
        newController.onScopeSweep = { [weak self] sweep in
            self?.scope.show(sweep)
        }
        receivedAudioLoss = (0, 0)
        newController.onAudio = { [weak self] block in
            guard let self else { return }
            if block.lostPackets != self.receivedAudioLoss.lost || block.latePackets != self.receivedAudioLoss.late {
                self.receivedAudioLoss = (block.lostPackets, block.latePackets)
            }
            self.audio.play(block)
            self.packet.process(block)
            self.recorder.write(block)
        }

        controller = newController
        connectionSampleRate = receiveSampleRate
        newController.connect()
    }

    /// One line in the Xcode console for each step of connecting, so a failure can be traced.
    private static func log(_ text: String) {
        print("[Link] \(text)")
    }

    // MARK: Automatic reconnect

    /// A first connection (at launch or from the button) that fails is also retried a few
    /// times, since the radio may still be holding an earlier session; wrong details are not.
    private static let firstConnectRetries = 4

    private func scheduleReconnect(after error: String) {
        guard !userDisconnected, !suspended, canReconnect else { return }
        if !hasConnectedOnce {
            guard reconnectAttempt < Self.firstConnectRetries, !IcomNetworkLink.isCredentialError(error) else { return }
        }
        reconnectAttempt += 1
        let delay = min(30, 1 << min(reconnectAttempt, 5))        // 2, 4, 8, 16, 30 s
        Self.log("retry \(reconnectAttempt) in \(delay) s after: \(error)")
        reconnectTask = Task { [weak self] in
            for remaining in stride(from: delay, to: 0, by: -1) {
                self?.reconnectMessage = "\(error) — reconnecting in \(remaining) s…"
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
            }
            guard let self else { return }
            self.reconnectTask = nil
            self.reconnectMessage = nil
            self.startConnection()
        }
    }

    private func cancelReconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnectMessage = nil
    }

    // MARK: Tuning and settings
    //
    // These run on the next turn of the main loop (see send), never during a screen update.

    func setMode(_ mode: OperatingMode) { send { $0.setMode(mode) } }
    func stepMode(_ direction: Int) { send { $0.stepMode(direction) } }
    /// Tunes by `steps` of the current tuning step.
    func tune(steps: Int) {
        let step = stepHz
        send { $0.tune(steps: steps, stepHz: step) }
    }
    func setFrequency(_ hz: Int) { send { $0.setFrequency(hz) } }
    func selectBand(_ band: Band) { send { $0.selectBand(band) } }
    /// +1 = next band up, -1 = next band down.
    func selectAdjacentBand(_ direction: Int) { send { $0.selectAdjacentBand(direction) } }
    func setFilter(_ filter: Int) { send { $0.setFilter(filter) } }
    func stepFilter() { send { $0.stepFilter() } }
    func setLevel(_ level: Level, to value: Int) { send { $0.setLevel(level, to: value) } }
    // Receiver functions
    func toggleFunction(_ function: RadioFunction) { send { $0.toggleFunction(function) } }
    func cyclePreamp() { send { $0.cyclePreamp() } }
    func selectMainBand() { send { $0.selectMainBand() } }
    func cycleAGC() { send { $0.cycleAGC() } }
    func adjustRIT(steps: Int) { send { $0.adjustRIT(steps: steps) } }
    func clearRIT() { send { $0.setRITOffset(0) } }
    func setDataMode(_ on: Bool) { send { $0.setDataMode(on) } }

    // Repeater
    func setDuplex(_ duplex: Duplex) { send { $0.setDuplex(duplex) } }
    func cycleDuplex() { send { $0.cycleDuplex() } }
    func setDuplexOffset(_ hz: Int) { send { $0.setDuplexOffset(hz) } }
    func setToneFrequency(tenths: Int) { send { $0.setToneFrequency(tenths: tenths) } }
    func refreshRepeater() { send { $0.refreshRepeater() } }

    // Receiver DSP: Twin PBT, notch, NR and NB levels
    func refreshReceiverDSP() { send { $0.refreshReceiverDSP() } }
    func centrePassband() { send { $0.centrePassband() } }
    func setFunction(_ function: RadioFunction, value: UInt8) { send { $0.setFunction(function, value: value) } }
    func refreshTransmitSettings() { send { $0.refreshTransmitSettings() } }

    // VFOs and split
    func selectVFO(_ vfo: VFO) { send { $0.selectVFO(vfo) } }
    func equalizeVFOs() { send { $0.equalizeVFOs() } }
    func exchangeVFOs() { send { $0.exchangeVFOs() } }
    func setSplit(_ on: Bool) { send { $0.setSplit(on) } }
    func splitUp(_ offsetHz: Int) { send { $0.splitUp(offsetHz) } }
    func refreshVFO() { send { $0.refreshVFO() } }

    // Memories and band stacking registers
    func readMemories(group: Int) { send { $0.readMemories(group: group) } }
    func recallMemory(group: Int, channel: Int) { send { $0.recallMemory(group: group, channel: channel) } }
    func leaveMemoryMode() { send { $0.leaveMemoryMode() } }
    func storeMemory(group: Int, channel: Int) { send { $0.storeMemory(group: group, channel: channel) } }
    func readBandStack(_ band: Band) { send { $0.readBandStack(band) } }
    func recall(_ entry: BandStackEntry) { send { $0.recall(entry) } }

    // GPS
    func readPosition() { send { $0.readPosition() } }

    /// The radio's GPS position if it was read in the last two minutes.
    var freshRadioPosition: RadioPosition? {
        guard let read = rig.radioPositionRead, Date().timeIntervalSince(read) < 120 else { return nil }
        return rig.radioPosition
    }

    // MARK: CW

    /// Sends `text` as CW. Returns why not, or nil once it has been passed to the radio.
    func sendCW(_ text: String) -> String? {
        guard transmitEnabled else { return "Transmit is off: switch on TX first." }
        guard rig.isConnected else { return "Not connected to the radio." }
        guard rig.isCW else { return "Choose CW or CW-R first." }
        guard !CWText.chunks(text).isEmpty else { return "Nothing the radio can send." }
        send { $0.sendCW(text) }
        return nil
    }

    func stopCW() { send { $0.stopCW() } }

    /// Sets the radio's MOD Input (voice and data) to the network (WLAN on the IC-705) so audio
    /// from this app is transmitted.
    func useNetworkAudio() { send { $0.useNetworkAudio() } }

    // MARK: Scope settings

    func setScopeMode(_ mode: ScopeMode) { send { $0.setScopeMode(mode) } }
    func toggleScopeMode() { send { $0.toggleScopeMode() } }
    func setScopeSpan(_ halfSpanHz: Int) { send { $0.setScopeSpan(halfSpanHz) } }
    func stepScopeSpan(_ direction: Int) { send { $0.stepScopeSpan(direction) } }
    func setScopeRef(_ dB: Double) { send { $0.setScopeRef(dB) } }
    func adjustScopeRef(by dB: Double) { send { $0.adjustScopeRef(by: dB) } }
    func setScopeSpeed(_ speed: ScopeSpeed) { send { $0.setScopeSpeed(speed) } }

    /// Runs `action` on the controller a moment later, on the main actor.
    /// SwiftUI controls may call their setters while the screen is being drawn, and the
    /// controller publishes its new state straight away; doing that mid-draw is not
    /// allowed ("Publishing changes from within view updates") and can loop.
    private func send(_ action: @escaping @Sendable @MainActor (RadioController) -> Void) {
        Task { @MainActor [weak self] in
            guard let controller = self?.controller else { return }
            action(controller)
        }
    }

    /// A slider's binding for a 0...255 level: shows the radio's value, sets it when moved.
    func levelBinding(_ level: Level) -> Binding<Double> {
        Binding(get: { Double(self.rig.levels[level] ?? 0) },
                set: { newValue in
                    let value = Int(newValue.rounded())
                    if value != self.rig.levels[level] { self.setLevel(level, to: value) }
                })
    }

    /// Coarser makes the step 10× bigger, finer 10× smaller, within the digits on display.
    func moveStepMarker(coarser: Bool) {
        let highest = FrequencyDisplay.highestPlace(for: rig.frequencyHz)
        stepHz = min(max(coarser ? stepHz * 10 : stepHz / 10, 1), highest)
    }

    // MARK: Audio

    func adjustVolume(by delta: Double) {
        volume = min(max(volume + delta, 0), 1)
    }

    // MARK: Transmit

    /// PTT pressed (or toggled on). Does nothing unless transmit is enabled and connected.
    func startTransmit() {
        guard transmitEnabled, rig.isConnected, !rig.transmitting, let controller else { return }
        transmitMessage = nil
        transmitRequested = true
        microphone.requestPermission { [weak self] granted in
            guard let self, self.transmitRequested, self.controller === controller else { return }
            guard granted else {
                self.transmitMessage = "Microphone access is off. Allow it in Settings / System Settings > Privacy."
                return
            }
            controller.startTransmit()
            self.microphone.start(sampleRate: controller.transmitSampleRate)
        }
    }

    /// PTT released (or toggled off). Safe to call at any time.
    private func stopMicrophone() {
        microphone.stop()
        transmitMeter.reset()
    }

    func stopTransmit() {
        transmitRequested = false
        stopMicrophone()
        if rig.transmitting { controller?.stopTransmit() }
    }

    /// End of an over: the microphone stops now, and the radio is released a moment later,
    /// once the last of the audio has been sent (see RadioController.endOver).
    func endOver() {
        transmitRequested = false
        stopMicrophone()
        if rig.transmitting { controller?.endOver() }
    }

    enum ClipTransmission: Equatable {
        case started(seconds: Double)
        case refused(String)
    }

    /// Transmits prepared audio, such as a packet. `make` is given the sample rate the radio
    /// expects. The radio is released when the clip has been played (RadioController.transmitClip).
    func transmitClip(make: (Double) -> [Float]) -> ClipTransmission {
        guard transmitEnabled else { return .refused("Transmit is off: switch on TX first.") }
        guard let controller, rig.isConnected else { return .refused("Not connected to the radio.") }
        guard !rig.transmitting else { return .refused("Already transmitting.") }
        guard let seconds = controller.transmitClip(make(controller.transmitSampleRate)) else {
            return .refused("The radio is still transmitting.")
        }
        transmitMessage = nil
        return .started(seconds: seconds)
    }

    /// Hold mode: press starts, release stops. Toggle mode: each press flips.
    func pttPressed() {
        if pttToggles && rig.transmitting {
            endOver()
        } else {
            startTransmit()
        }
    }

    func pttReleased() {
        if !pttToggles { endOver() }
    }

    // MARK: Private

    private func update(_ state: RigState, from controller: RadioController) {
        if state.statusText != rig.statusText { Self.log(state.statusText) }
        let justConnected = state.isConnected && !rig.isConnected
        let wasTransmitting = rig.transmitting
        rig = state
        if controller.profile.modelName != profile.modelName {
            profile = controller.profile
            scope.maxAmplitude = profile.scopeMaxAmplitude
        }
        if justConnected {
            reconnectAttempt = 0
            hasConnectedOnce = true
            controller.startScope()
        }
        if wasTransmitting && !state.transmitting {
            transmitRequested = false
            stopMicrophone()                       // time limit, radio unkeyed, or lost link
            if let reason = state.transmitStopReason { transmitMessage = reason }
        }
        if case .disconnected(let error) = state.connection {
            self.controller = nil
            connectionSampleRate = nil
            audio.stop()
            stopMicrophone()
            recorder.stop()
            if let error { scheduleReconnect(after: error) }
        }
    }
}

extension RigState {
    var isDisconnected: Bool {
        if case .disconnected = connection { return true }
        return false
    }

    /// One line for the status display.
    var statusText: String {
        switch connection {
        case .disconnected(let error): return error ?? "Not connected"
        case .connecting(let step): return step
        case .connected: return transmitting ? "Transmitting" : "Connected"
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
