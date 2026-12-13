// GUI LAYER
// Main screen: connection bar, tuning panel, band bar, receiver controls, scope.
//
// Keyboard (iPad with keyboard, Mac):
//   ← / →   move the ▼ step marker to the next coarser / finer digit
//   ↑ / ↓   next band up / down
// While a text field is being edited the arrows stay with the text field.

import SwiftUI

struct ContentView: View {
    @StateObject private var store = RadioStore()
    @AppStorage("tuningStep") private var stepHz = RigProfile.ic705.defaultTuningStep   // chosen in TuningPanel
    @FocusState private var keyboardFocus: Bool

    var body: some View {
        VStack(spacing: 0) {
            ConnectionBar(store: store)
            Divider()
            TuningPanel(store: store)
            BandBar(store: store)
            ReceiverPanel(store: store)
            Divider()
            // Scope taps round to the tuning step, but never coarser than 1 kHz.
            ScopePanel(scope: store.scope, tunedHz: store.rig.frequencyHz,
                       tapStepHz: min(max(stepHz, 1), 1_000)) { hz in
                store.setFrequency(hz)
                keyboardFocus = true                 // arrows work again after using the scope
            }
        }
        .background(Color.black)
        .focusable()
        .focused($keyboardFocus)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { moveStepMarker(coarser: true); return .handled }
        .onKeyPress(.rightArrow) { moveStepMarker(coarser: false); return .handled }
        .onKeyPress(.upArrow) { store.selectAdjacentBand(1); return .handled }
        .onKeyPress(.downArrow) { store.selectAdjacentBand(-1); return .handled }
        .onAppear { keyboardFocus = true }
        .onChange(of: store.rig.isConnected) { _, connected in
            if connected { keyboardFocus = true }    // leave the password field once connected
        }
    }

    /// ← makes the step 10× coarser, → 10× finer, within the digits on display.
    private func moveStepMarker(coarser: Bool) {
        let highest = FrequencyDisplay.highestPlace(for: store.rig.frequencyHz)
        let next = coarser ? stepHz * 10 : stepHz / 10
        stepHz = min(max(next, 1), highest)
    }
}

#Preview {
    ContentView()
}
