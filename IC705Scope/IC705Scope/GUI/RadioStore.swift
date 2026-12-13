// GUI LAYER
//
// Owns the RadioController and publishes its RigState for the views.
// This is the one file where the layers are wired together:
//     RadioController(link: IcomNetworkLink(...), profile: .ic705)
// To use a different link (Bluetooth, USB) or radio, change connect() only.
//
// Feature models (ScopeModel today; meters, memories, … later) hang off this store.

import SwiftUI

@MainActor
final class RadioStore: ObservableObject {

    @Published private(set) var rig = RigState()
    let scope: ScopeModel
    let profile: RigProfile

    private var controller: RadioController?

    init(profile: RigProfile = .ic705) {
        self.profile = profile
        self.scope = ScopeModel(maxAmplitude: profile.scopeMaxAmplitude)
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

    func tune(by hz: Int) {
        controller?.tune(by: hz)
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
