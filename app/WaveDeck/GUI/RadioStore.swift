// GUI LAYER
//
// Owns the RadioController and publishes its RigState for the views.
// This is the one file where the layers are wired together:
//     RadioController(link: IcomNetworkLink(...), profile: .ic705)
// To use a different link (Bluetooth, USB) or radio, change makeController() only.
//
// Also here, because they span connections:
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
    let profile: RigProfile
    /// Packet radio (TNC) receive and APRS, fed with the received audio.
    let packet = PacketModel()
    /// Recording of the received audio to WAV files.
    let recorder = AudioRecorder()

    // Audio settings, kept between launches.
    @Published var audioOn: Bool {
        didSet {
            UserDefaults.standard.set(audioOn, forKey: "audioOn")
            audio.isMuted = !audioOn
        }
    }
    @Published var volume: Double {
        didSet {
            UserDefaults.standard.set(volume, forKey: "audioVolume")
            audio.volume = Float(volume)
        }
    }

    // Transmit settings, kept between launches. Transmit is off until enabled.
    @Published var transmitEnabled: Bool {
        didSet {
            UserDefaults.standard.set(transmitEnabled, forKey: "transmitEnabled")
            if !transmitEnabled { stopTransmit() }
        }
    }
    /// false: hold PTT to talk. true: press once to transmit, again to stop.
    @Published var pttToggles: Bool {
        didSet { UserDefaults.standard.set(pttToggles, forKey: "pttToggles") }
    }
    @Published var micGain: Double {
        didSet {
            UserDefaults.standard.set(micGain, forKey: "micGain")
            microphone.micGain = Float(micGain)
        }
    }
    @Published private(set) var transmitMessage: String?
    /// Peak level of the audio being sent, for the meter beside the MIC slider.
    let transmitMeter = TransmitMeter()

    @Published var autoReconnect: Bool {
        didSet { UserDefaults.standard.set(autoReconnect, forKey: "autoReconnect") }
    }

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
    /// Only reconnect automatically once these details have worked (not after a bad password).
    private var hasConnectedOnce = false
    /// PTT is down (or toggled on); checked again after the microphone permission prompt.
    private var transmitRequested = false

    init(profile: RigProfile = .ic705) {
        self.profile = profile
        self.scope = ScopeModel(maxAmplitude: profile.scopeMaxAmplitude)
        self.audio = AudioPlayer()
        self.microphone = MicrophoneCapture()
        let defaults = UserDefaults.standard
        self.audioOn = defaults.object(forKey: "audioOn") as? Bool ?? true
        self.volume = defaults.object(forKey: "audioVolume") as? Double ?? 0.8
        self.transmitEnabled = defaults.object(forKey: "transmitEnabled") as? Bool ?? false
        self.pttToggles = defaults.object(forKey: "pttToggles") as? Bool ?? false
        self.micGain = defaults.object(forKey: "micGain") as? Double ?? 1.0
        self.autoReconnect = defaults.object(forKey: "autoReconnect") as? Bool ?? true
        audio.isMuted = !audioOn
        audio.volume = Float(volume)
        microphone.micGain = Float(micGain)
        microphone.onAudio = { [weak self] block in
            self?.controller?.sendTransmitAudio(block)
            self?.transmitMeter.show(block.samples)
        }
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

    // MARK: Connection

    func connect(host: String, username: String, password: String) {
        lastCredentials = Credentials(host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                                      username: username, password: password)
        userDisconnected = false
        reconnectAttempt = 0
        hasConnectedOnce = false
        cancelReconnect()
        startConnection()
    }

    /// Connects again with the last details (e.g. from a keyboard shortcut).
    func reconnect() {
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
        let link = IcomNetworkLink(settings: .init(host: c.host, username: c.username, password: c.password))
        return RadioController(link: link, profile: profile)
    }

    private func startConnection() {
        guard let credentials = lastCredentials else { return }
        controller?.disconnect()
        let newController = makeController(credentials)

        newController.onStateChange = { [weak self, weak newController] state in
            guard let self, let newController, newController === self.controller else { return }
            self.update(state, from: newController)
        }
        newController.onScopeSweep = { [weak self] sweep in
            self?.scope.show(sweep)
        }
        newController.onAudio = { [weak self] block in
            self?.audio.play(block)
            self?.packet.process(block)
            self?.recorder.write(block)
        }

        controller = newController
        newController.connect()
    }

    // MARK: Automatic reconnect

    private func scheduleReconnect(after error: String) {
        guard autoReconnect, hasConnectedOnce, !userDisconnected, !suspended, canReconnect else { return }
        reconnectAttempt += 1
        let delay = min(30, 1 << min(reconnectAttempt, 5))        // 2, 4, 8, 16, 30 s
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
    func tune(steps: Int, stepHz: Int) { send { $0.tune(steps: steps, stepHz: stepHz) } }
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

    /// Sets the radio's MOD Input (voice and data) to WLAN so audio from this app is transmitted.
    func useWLANAudio() { send { $0.useWLANAudio() } }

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
        let justConnected = state.isConnected && !rig.isConnected
        let wasTransmitting = rig.transmitting
        rig = state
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
            audio.stop()
            stopMicrophone()
            recorder.stop()
            if let error { scheduleReconnect(after: error) }
        }
    }
}

extension RigState {
    /// One line for the status display.
    var statusText: String {
        switch connection {
        case .disconnected(let error): return error ?? "Not connected"
        case .connecting(let step): return step
        case .connected: return transmitting ? "Transmitting" : "Connected"
        }
    }
}
