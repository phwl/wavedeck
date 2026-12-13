// GUI LAYER
//
// Owns the RadioController and publishes its RigState for the views.
// This is the one file where the layers are wired together:
//     RadioController(link: IcomNetworkLink(...), profile: .ic705)
// To use a different link (Bluetooth, USB) or radio, change connect() only.
//
// Feature models (ScopeModel, AudioPlayer; meters, memories, … later) hang off this store.

import SwiftUI

@MainActor
final class RadioStore: ObservableObject {

    @Published private(set) var rig = RigState()
    let scope: ScopeModel
    let profile: RigProfile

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

    private var controller: RadioController?
    private let audio: AudioPlayer

    init(profile: RigProfile = .ic705) {
        self.profile = profile
        self.scope = ScopeModel(maxAmplitude: profile.scopeMaxAmplitude)
        self.audio = AudioPlayer()
        let defaults = UserDefaults.standard
        self.audioOn = defaults.object(forKey: "audioOn") as? Bool ?? true
        self.volume = defaults.object(forKey: "audioVolume") as? Double ?? 0.8
        audio.isMuted = !audioOn
        audio.volume = Float(volume)
    }

    // MARK: Connection

    func connect(host: String, username: String, password: String) {
        controller?.disconnect()

        let link = IcomNetworkLink(settings: .init(
            host: host.trimmingCharacters(in: .whitespaces),
            username: username,
            password: password))
        let newController = RadioController(link: link, profile: profile)

        newController.onStateChange = { [weak self, weak newController] state in
            guard let self, let newController, newController === self.controller else { return }
            self.update(state, from: newController)
        }
        newController.onScopeSweep = { [weak self] sweep in
            self?.scope.show(sweep)
        }
        newController.onAudio = { [weak self] block in
            self?.audio.play(block)
        }

        controller = newController
        newController.connect()
    }

    func disconnect() {
        controller?.disconnect()
    }

    // MARK: Tuning

    func setMode(_ mode: OperatingMode) {
        controller?.setMode(mode)
    }

    func tune(steps: Int, stepHz: Int) {
        controller?.tune(steps: steps, stepHz: stepHz)
    }

    func setFrequency(_ hz: Int) {
        controller?.setFrequency(hz)
    }

    func selectBand(_ band: Band) {
        controller?.selectBand(band)
    }

    /// +1 = next band up, -1 = next band down.
    func selectAdjacentBand(_ direction: Int) {
        controller?.selectAdjacentBand(direction)
    }

    func setFilter(_ filter: Int) {
        controller?.setFilter(filter)
    }

    func setLevel(_ level: Level, to value: Int) {
        controller?.setLevel(level, to: value)
    }

    // MARK: Private

    private func update(_ state: RigState, from controller: RadioController) {
        let justConnected = state.isConnected && !rig.isConnected
        rig = state
        if justConnected {
            controller.startScope()
        }
        if case .disconnected = state.connection {
            self.controller = nil
            audio.stop()
        }
    }
}

extension RigState {
    /// One line for the status display.
    var statusText: String {
        switch connection {
        case .disconnected(let error): return error ?? "Not connected"
        case .connecting(let step): return step
        case .connected: return "Connected"
        }
    }
}
