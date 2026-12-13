// GUI LAYER
// Connect button (green while connected, red otherwise) with the address, user ID and
// password in a pop-up beside it, the keyboard and Packet buttons, and the status.
// With Auto-connect on, the app connects at launch using the last address, user ID and
// the password saved in the Keychain (once per launch, so Disconnect stays disconnected).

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
    @State private var showKeyMap = false
    @State private var showPacket = false
    @State private var showConnection = false

    @AppStorage("radioHost") private var host = ""
    @AppStorage("radioUser") private var username = ""
    @AppStorage("rememberPassword") private var rememberPassword = true
    @AppStorage("autoConnect") private var autoConnect = true
    @State private var password = ""            // kept in the Keychain, not in settings
    @State private var didAutoConnect = false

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
                showPacket = true
            } label: {
                PacketButtonLabel(messages: store.packet.messages)
            }
            .buttonStyle(.bordered)
            .help("Packet: APRS, messages and audio recording")
            .sheet(isPresented: $showPacket) {
                PacketView(store: store, packet: store.packet, recorder: store.recorder,
                           messages: store.packet.messages)
            }

            Spacer()
            status
        }
        .padding()
        .background(.bar)
        .onAppear {
            loadSavedPassword()
            autoConnectIfReady()
            if host.isEmpty || username.isEmpty { showConnection = true }      // first launch
        }
        .onChange(of: host) { _, _ in loadSavedPassword() }
        .onChange(of: username) { _, _ in loadSavedPassword() }
    }

    // MARK: Connect button and its pop-up

    /// Connect or Disconnect: green while connected, red otherwise. The arrow beside it
    /// opens the connection details.
    private var connectButton: some View {
        HStack(spacing: 1) {
            Button(stateTitle, action: toggleConnection)
                .help(isIdle ? "Click to connect" : "Click to disconnect")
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
            TextField("Radio IP address", text: $host)
                .plainTextEntry(numeric: true)
                .focused(focusedField, equals: .host)
            TextField("Network user ID", text: $username)
                .plainTextEntry()
                .focused(focusedField, equals: .username)
            SecureField("Password", text: $password)
                .focused(focusedField, equals: .password)
                .onSubmit {                             // Return connects
                    connectIfIdle()
                    showConnection = false
                }
            Toggle("Remember password", isOn: $rememberPassword)
            Toggle("Connect automatically at launch", isOn: $autoConnect)
                .disabled(!rememberPassword)            // needs the saved password
            Text(store.reconnectMessage ?? store.rig.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Access point mode: 192.168.59.1")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(actionTitle) {
                    toggleConnection()
                    if !isIdle || store.isReconnectPending { showConnection = false }
                }
                .buttonStyle(.borderedProminent)
                .tint(store.rig.isConnected ? .green : .red)
                .disabled(isIdle && !store.isReconnectPending && (host.isEmpty || username.isEmpty))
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
            Text(store.reconnectMessage ?? store.rig.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .multilineTextAlignment(.trailing)
        }
    }

    private var isIdle: Bool {
        if case .disconnected = store.rig.connection { return true }
        return false
    }

    /// Label of the bar button, which shows the state of the link.
    private var stateTitle: String {
        if store.isReconnectPending { return "Reconnecting…" }
        if store.rig.isConnected { return "Connected" }
        return isIdle ? "Disconnected" : "Connecting…"
    }

    /// Label of the button in the pop-up, which names the action.
    private var actionTitle: String {
        if store.isReconnectPending { return "Cancel" }
        return isIdle ? "Connect" : "Disconnect"
    }

    private func toggleConnection() {
        if store.isReconnectPending || !isIdle {
            store.disconnect()
        } else if host.isEmpty || username.isEmpty {
            showConnection = true                      // nothing to connect with yet
        } else {
            connectIfIdle()
        }
    }

    private func connectIfIdle() {
        guard isIdle, !host.isEmpty, !username.isEmpty else { return }
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if rememberPassword {
            PasswordStore.save(password, host: h, username: u)
        } else {
            PasswordStore.delete(host: h, username: u)
        }
        store.connect(host: h, username: u, password: password)
    }

    /// Connects once at launch when Auto-connect is on and everything needed is saved.
    private func autoConnectIfReady() {
        guard autoConnect, rememberPassword, !didAutoConnect,
              !host.isEmpty, !username.isEmpty, !password.isEmpty else { return }
        didAutoConnect = true
        connectIfIdle()
    }

    private func loadSavedPassword() {
        guard rememberPassword else { return }
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if let saved = PasswordStore.load(host: h, username: u) {
            password = saved
        }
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
