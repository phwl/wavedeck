// GUI LAYER
// Main screen: connection bar, tuning, bands, receiver, transmit, scope controls, scope.
// The panels wrap their controls onto more lines when the window is narrow (FlowRow.swift):
// an iPad in portrait, or in landscape with the Packet panel open beside them.
//
// Keyboard: every key is looked up in the KeyMap (change them with the keyboard button
// in the connection bar). While a text field is being edited, keys stay with the field.
//
// Safety: transmit stops whenever the app stops being the active app (key-up events can
// be lost then), and on iPad the connection is released in the background and restored
// on return. On the Mac, closing this window releases the radio, closes the Packet window
// and quits.

import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ContentView: View {
    @ObservedObject var store: RadioStore          // created by WaveDeckApp, shared with the Packet window
    @StateObject private var keyMap = KeyMap()
    @State private var showPacket = false          // iPad: the Packet panel at the side
    @FocusState private var keyboardFocus: Bool
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @Environment(\.dismissWindow) private var dismissWindow
    #endif

    var body: some View {
        VStack(spacing: 0) {
            ConnectionBar(store: store, keyMap: keyMap, showPacket: $showPacket)
            Divider()
            TuningPanel(store: store)
            BandBar(store: store)
            ReceiverPanel(store: store)
            TransmitPanel(store: store)
            ScopeControlBar(store: store, scope: store.scope)
            Divider()
            // Scope taps round to the tuning step, but never coarser than 1 kHz.
            ScopePanel(scope: store.scope, tunedHz: store.rig.frequencyHz,
                       tapStepHz: min(max(store.stepHz, 1), 1_000)) { hz in
                store.setFrequency(hz)
                keyboardFocus = true                 // keys work again after using the scope
            }
            .frame(minHeight: 160)                   // never squeezed out by wrapped control rows
        }
        .measuresNarrowLayout()                      // compact panels below 1000 points (FlowRow.swift)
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
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            store.releaseBeforeQuit()
        }
        .onDisappear {
            // The main window was closed: release the radio and close the Packet window too.
            // With no window left, the app then quits (WaveDeckAppDelegate).
            store.releaseBeforeQuit()
            dismissWindow(id: PacketView.windowID)
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.stopTransmit() }
            #if os(iOS)
            if phase == .background { store.suspend() }
            if phase == .active { store.resume() }
            #endif
        }
        #if os(iOS)
        // Packet beside the main controls rather than over them, so the scope stays in view.
        .inspector(isPresented: $showPacket) {
            PacketView(store: store, packet: store.packet, recorder: store.recorder,
                       messages: store.packet.messages, onClose: { showPacket = false })
                .inspectorColumnWidth(min: 380, ideal: 460, max: 640)
        }
        #endif
    }

    // MARK: Keyboard

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        // Typing in any text field (connection pop-up, Packet panel): every key belongs to it.
        guard !TextEntryFocus.shared.isEditing else { return .ignored }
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
        case .stepCoarser: store.moveStepMarker(coarser: true)
        case .stepFiner: store.moveStepMarker(coarser: false)
        case .tuneUp: store.tune(steps: 1)
        case .tuneDown: store.tune(steps: -1)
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
        case .connectToggle: store.toggleConnection()
        }
    }
}

#Preview {
    ContentView(store: RadioStore())
}
