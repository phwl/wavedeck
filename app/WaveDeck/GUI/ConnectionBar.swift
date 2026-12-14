// GUI LAYER
// Connect button (green while connected, red otherwise) with the address, user ID and
// password in a pop-up beside it, the keyboard and Packet buttons, and the status.
// The details themselves are kept by RadioStore, which also connects at launch when
// "Connect automatically at launch" is on.

import SwiftUI

/// The connection bar's text fields. ContentView watches which one is being edited so its
/// keyboard shortcuts (e.g. "." for reference level) never take keys away from a field.
enum ConnectionField: Hashable {
    case host, username, password
}

struct ConnectionBar: View {
    @ObservedObject var store: RadioStore
    @ObservedObject var keyMap: KeyMap
    var focusedField: FocusState<ConnectionField?>.Binding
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

            Spacer()
            status
        }
        .padding()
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
            .popover(isPresented: $showConnection, arrowEdge: .bottom) {
                connectionSettings
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(store.rig.isConnected ? .green : .red)
    }

    private var connectionSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connection").font(.headline)
            TextField("Radio IP address", text: $store.host)
                .plainTextEntry(numeric: true)
                .focused(focusedField, equals: .host)
            TextField("Network user ID", text: $store.username)
                .plainTextEntry()
                .focused(focusedField, equals: .username)
            SecureField("Password", text: $store.password)
                .focused(focusedField, equals: .password)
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
        .frame(width: 340)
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
                if !store.rig.radioName.isEmpty {
                    Text(store.rig.radioName).font(.headline)
                }
            }
            Text(store.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .multilineTextAlignment(.trailing)
        }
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
        #else
        self.autocorrectionDisabled()
        #endif
    }
}
