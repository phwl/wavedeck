// GUI LAYER
// Connect button (green while connected, red otherwise), volume, model and status with the address, user ID and
// password in a pop-up beside it (a sheet on the iPad, so the keyboard cannot push it off the screen), the keyboard and Packet buttons, and the status.
// The details themselves are kept by RadioStore, which also connects at launch when
// "Connect automatically at launch" is on.

import SwiftUI

struct ConnectionBar: View {
    @ObservedObject var store: RadioStore
    @ObservedObject var keyMap: KeyMap
    /// iPad: shows the Packet panel. (On the Mac, Packet opens in its own window.)
    @Binding var showPacket: Bool
    @State private var showKeyMap = false
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    @State private var showConnection = false

    var body: some View {
        HStack(spacing: 12) {
            connectButton

            Button {
                showKeyMap = true
            } label: {
                Image(systemName: "keyboard")
            }
            .buttonStyle(.bordered)
            .help("Keyboard shortcuts")
            .sheet(isPresented: $showKeyMap) {
                KeyMapView(keyMap: keyMap)
            }

            Button {
                #if os(macOS)
                openWindow(id: PacketView.windowID)
                #else
                showPacket.toggle()
                #endif
            } label: {
                PacketButtonLabel(messages: store.packet.messages)
            }
            .buttonStyle(.bordered)
            .help("Packet: APRS, messages and audio recording")

            ScopeSettingsButton(scope: store.scope)

            Spacer(minLength: 12)
            AudioControls(store: store)
            status
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .onAppear {
            store.connectAtLaunch()
            if !store.hasConnectionDetails { showConnection = true }     // first launch
        }
    }

    // MARK: Connect button and its pop-up

    /// Shows the state of the link: green while connected, red otherwise. Pressing it
    /// connects or disconnects; the arrow beside it opens the connection details.
    private var connectButton: some View {
        HStack(spacing: 1) {
            Button(stateTitle) {
                if !store.toggleConnection() { showConnection = true }      // nothing to connect with yet
            }
            .help(store.rig.isDisconnected ? "Click to connect" : "Click to disconnect")
            Button {
                showConnection.toggle()
            } label: {
                Image(systemName: "chevron.down")
            }
            .accessibilityLabel("Connection settings")
            .help("Connection settings")
            #if os(iOS)
            // A sheet on the iPad: a popover from the top bar is pushed up off the screen when the
            // keyboard appears, which hid the address field. The sheet scrolls clear of the keyboard.
            .sheet(isPresented: $showConnection) {
                NavigationStack {
                    ScrollView {
                        connectionSettings
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .navigationTitle("Connection")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showConnection = false }
                        }
                    }
                }
                .presentationDetents([.large])
            }
            #else
            .popover(isPresented: $showConnection, arrowEdge: .bottom) {
                connectionSettings
            }
            #endif
        }
        .buttonStyle(.borderedProminent)
        .tint(store.rig.isConnected ? .green : .red)
    }

    private var connectionSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            #if os(macOS)
            Text("Connection").font(.headline)             // the iPad sheet has it as its title
            #endif
            TextField("Radio IP address", text: $store.host)
                .plainTextEntry(numeric: true)
            TextField("Network user ID", text: $store.username)
                .plainTextEntry()
            SecureField("Password", text: $store.password)
                .reportsTextEditing()
                .onSubmit {                             // Return connects
                    store.connectIfIdle()
                    showConnection = false
                }
            Toggle("Remember password", isOn: $store.rememberPassword)
            Toggle("Connect automatically at launch", isOn: $store.autoConnect)
                .disabled(!store.rememberPassword)      // needs the saved password
            Toggle("High-quality audio (16 kHz)", isOn: $store.highQualityAudio)
                .help("16 kHz sounds better and helps packet decoding; 8 kHz halves the Wi-Fi traffic. Used from the next connection.")
            if let rate = store.connectionSampleRate, rate != store.receiveSampleRate {
                Text("Audio is \(rate / 1000) kHz until you reconnect.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Text(store.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Access point mode: 192.168.59.1")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(actionTitle) {
                    if store.toggleConnection() { showConnection = false }
                }
                .buttonStyle(.borderedProminent)
                .tint(store.rig.isConnected ? .green : .red)
                .disabled(store.rig.isDisconnected && !store.isReconnectPending && !store.hasConnectionDetails)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding()
        #if os(macOS)
        .frame(width: 340)
        #else
        .frame(maxWidth: 460)
        #endif
    }

    private var status: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 8) {
                if store.rig.transmitting {
                    Text("TX")
                        .font(.headline.monospaced())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 1)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                        .accessibilityLabel("Transmitting")
                }
                if !radioTitle.isEmpty {
                    Text(radioTitle)
                        .font(.headline)
                        .help("Radio model, identified at login from its transceiver ID")
                }
            }
            if let supply = supplyText {
                Text(supply.text)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(supply.low ? Color.red : Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .help("Supply voltage (Vd) and current (Id) at the radio")
            }
            if let ownName = radioOwnName {
                Text("named \(ownName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if store.rig.isConnected && !store.rig.profileMatched {
                Text("No profile for this radio: \(store.profile.modelName) settings used, untested")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if store.rig.isConnected && store.rig.satelliteMode {
                Text("Satellite mode is on: not supported, turn it off on the radio")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if store.rig.isConnected && store.rig.subBandSelected {
                Button("Sub band selected: use main band") { store.selectMainBand() }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.orange)
                    .help("The radio transmits only on its main band, which WaveDeck controls")
            }
            if let detail = statusDetail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    /// The status, unless it only repeats the connect button ("Connected", "Disconnected"):
    /// a step of connecting, an error, a pending reconnect or "Transmitting".
    private var statusDetail: String? {
        let text = store.statusText
        return ["Connected", "Not connected", stateTitle].contains(text) ? nil : text
    }

    /// "12.5 V  1.2 A" (Vd and Id), on radios that report them; low below 6.5 V, as a battery
    /// running down.
    private var supplyText: (text: String, low: Bool)? {
        guard store.rig.isConnected, store.profile.supplyVoltageScale != nil, let volts = store.rig.supplyVolts else {
            return nil
        }
        let amps = store.rig.supplyAmps.map { String(format: "  %.1f A", $0) } ?? ""
        return (String(format: "%.1f V", volts) + amps, volts < 6.5)
    }

    /// The detected model ("IC-9700"), or the name the radio gave if it is not yet identified.
    private var radioTitle: String {
        store.rig.detectedModel.isEmpty ? store.rig.radioName : store.rig.detectedModel
    }

    /// The radio's own name when its owner has changed it from the model name.
    private var radioOwnName: String? {
        let name = store.rig.radioName, model = store.rig.detectedModel
        guard !name.isEmpty, !model.isEmpty else { return nil }
        let plain = { (s: String) in s.uppercased().filter { $0.isLetter || $0.isNumber } }
        return plain(name) == plain(model) ? nil : name
    }

    /// Label of the bar button, which shows the state of the link.
    private var stateTitle: String {
        if store.isReconnectPending { return "Reconnecting…" }
        if store.rig.isConnected { return "Connected" }
        return store.rig.isDisconnected ? "Disconnected" : "Connecting…"
    }

    /// Label of the button in the pop-up, which names the action.
    private var actionTitle: String {
        if store.isReconnectPending { return "Cancel" }
        return store.rig.isDisconnected ? "Connect" : "Disconnect"
    }
}

extension View {
    /// No autocorrection or auto-capitals, for call signs, addresses and the like (used on the
    /// connection bar and the Packet screen). The keyboard options exist only on iPadOS/iOS.
    @ViewBuilder
    func plainTextEntry(numeric: Bool = false) -> some View {
        #if os(iOS)
        self.keyboardType(numeric ? .numbersAndPunctuation : .default)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .reportsTextEditing()
        #else
        self.autocorrectionDisabled()
            .reportsTextEditing()
        #endif
    }
}

/// Shows or hides the row of scope settings (mode, span, level, speed, waterfall look), to give
/// the waterfall more height; lit while the row is shown.
struct ScopeSettingsButton: View {
    @ObservedObject var scope: ScopeModel

    var body: some View {
        Button {
            scope.showSettings.toggle()
        } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .buttonStyle(.bordered)
        .tint(scope.showSettings ? .accentColor : .secondary)
        .help(scope.showSettings ? "Hide the scope settings" : "Show the scope settings")
        .accessibilityLabel("Scope settings")
    }
}
