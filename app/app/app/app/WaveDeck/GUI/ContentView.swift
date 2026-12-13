// GUI LAYER
// Main screen: connection bar, tuning, bands, receiver, transmit, scope controls, scope.
//
// Keyboard: every key is looked up in the KeyMap (change them with the keyboard button
// in the connection bar). While a text field is being edited, keys stay with the field.
//
// Safety: transmit stops whenever the app stops being the active app (key-up events can
// be lost then), and on iPad the connection is released in the background and restored
// on return.

import SwiftUI

struct ContentView: View {
    @StateObject private var store = RadioStore()
    @StateObject private var keyMap = KeyMap()
    @AppStorage("tuningStep") private var stepHz = RigProfile.ic705.defaultTuningStep   // chosen in TuningPanel
    @FocusState private var keyboardFocus: Bool
    @FocusState private var editingField: ConnectionField?      // a text field being typed in
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            ConnectionBar(store: store, keyMap: keyMap, focusedField: $editingField)
            Divider()
            TuningPanel(store: store)
            BandBar(store: store)
            ReceiverPanel(store: store)
            TransmitPanel(store: store)
            ScopeControlBar(store: store, scope: store.scope)
            Divider()
            // Scope taps round to the tuning step, but never coarser than 1 kHz.
            ScopePanel(scope: store.scope, tunedHz: store.rig.frequencyHz,
                       tapStepHz: min(max(stepHz, 1), 1_000)) { hz in
                store.setFrequency(hz)
                keyboardFocus = true                 // keys work again after using the scope
            }
        }
        .background(Color.black)
        .overlay {
            // Unmistakable on-air indicator: red frame round the whole window.
            if store.rig.transmitting {
                Rectangle()
                    .strokeBorder(Color.red, lineWidth: 4)
                    .allowsHitTesting(false)
            }
        }
        .focusable()
        .focused($keyboardFocus)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat, .up]) { press in handle(press) }
        .onAppear { keyboardFocus = true }
        .onChange(of: store.rig.isConnected) { _, connected in
            if connected { keyboardFocus = true }    // leave the password field once connected
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.stopTransmit() }
            #if os(iOS)
            if phase == .background { store.suspend() }
            if phase == .active { store.resume() }
            #endif
        }
    }

    // MARK: Keyboard

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        // Typing in the address, user ID or password field: every key belongs to the field.
        guard editingField == nil else { return .ignored }
        guard let command = keyMap.command(for: press) else { return .ignored }
        let phase = press.phase
        // Act a moment later, not inside SwiftUI's key handling, so state changes are never
        // published while views are updating.
        Task { @MainActor in
            switch phase {
            case .down:
                perform(command)
            case .repeat:
                if command.repeats { perform(command) }
            case .up:
                if command == .ptt { store.pttReleased() }
            default:
                break
            }
        }
        return .handled
    }

    private func perform(_ command: KeyCommand) {
        switch command {
        case .stepCoarser: moveStepMarker(coarser: true)
        case .stepFiner: moveStepMarker(coarser: false)
        case .tuneUp: store.tune(steps: 1, stepHz: stepHz)
        case .tuneDown: store.tune(steps: -1, stepHz: stepHz)
        case .bandUp: store.selectAdjacentBand(1)
        case .bandDown: store.selectAdjacentBand(-1)
        case .modeNext: store.stepMode(1)
        case .modePrevious: store.stepMode(-1)
        case .filterNext: store.stepFilter()
        case .preampNext: store.cyclePreamp()
        case .attenuatorToggle: store.toggleFunction(.attenuator)
        case .agcNext: store.cycleAGC()
        case .nbToggle: store.toggleFunction(.noiseBlanker)
        case .nrToggle: store.toggleFunction(.noiseReduction)
        case .ritToggle: store.toggleFunction(.rit)
        case .ritUp: store.adjustRIT(steps: 1)
        case .ritDown: store.adjustRIT(steps: -1)
        case .ritClear: store.clearRIT()
        case .dataToggle: store.setDataMode(!(store.rig.dataMode ?? false))
        case .duplexNext: store.cycleDuplex()
        case .toneToggle: store.toggleFunction(.repeaterTone)
        case .spanWider: store.stepScopeSpan(1)
        case .spanNarrower: store.stepScopeSpan(-1)
        case .refUp: store.adjustScopeRef(by: store.profile.scopeRefStep)
        case .refDown: store.adjustScopeRef(by: -store.profile.scopeRefStep)
        case .scopeModeToggle: store.toggleScopeMode()
        case .pauseToggle: store.scope.togglePause()
        case .muteToggle: store.audioOn.toggle()
        case .volumeUp: store.adjustVolume(by: 0.05)
        case .volumeDown: store.adjustVolume(by: -0.05)
        case .ptt: store.pttPressed()
        case .connectToggle:
            if case .disconnected = store.rig.connection, !store.isReconnectPending {
                store.reconnect()
            } else {
                store.disconnect()
            }
        }
    }

    /// Coarser makes the step 10× bigger, finer 10× smaller, within the digits on display.
    private func moveStepMarker(coarser: Bool) {
        let highest = FrequencyDisplay.highestPlace(for: store.rig.frequencyHz)
        let next = coarser ? stepHz * 10 : stepHz / 10
        stepHz = min(max(next, 1), highest)
    }
}

#Preview {
    ContentView()
}
