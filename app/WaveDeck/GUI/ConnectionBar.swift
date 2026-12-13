// GUI LAYER
// Address, user ID, password, connect button and status.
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

    @AppStorage("radioHost") private var host = ""
    @AppStorage("radioUser") private var username = ""
    @AppStorage("rememberPassword") private var rememberPassword = true
    @AppStorage("autoConnect") private var autoConnect = true
    @State private var password = ""            // kept in the Keychain, not in settings
    @State private var didAutoConnect = false

    var body: some View {
        HStack(spacing: 12) {
            TextField("Radio IP address", text: $host)
                .plainTextEntry(numeric: true)
                .focused(focusedField, equals: .host)
                .frame(maxWidth: 180)
            TextField("Network user ID", text: $username)
                .plainTextEntry()
                .focused(focusedField, equals: .username)
                .frame(maxWidth: 160)
            SecureField("Password", text: $password)
                .focused(focusedField, equals: .password)
                .frame(maxWidth: 160)
                .onSubmit(connectIfIdle)            // Return connects
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Remember", isOn: $rememberPassword)
                Toggle("Auto-connect", isOn: $autoConnect)
                    .disabled(!rememberPassword)      // needs the saved password
            }
            .font(.caption)
            .controlSize(.small)
            .fixedSize()

            Button(buttonTitle, action: toggleConnection)
                .buttonStyle(.borderedProminent)
                .disabled(isIdle && !store.isReconnectPending && (host.isEmpty || username.isEmpty))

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
                Image(systemName: "dot.radiowaves.left.and.right")
            }
            .buttonStyle(.bordered)
            .help("Packet: APRS decoder and audio recording")
            .sheet(isPresented: $showPacket) {
                PacketView(store: store, packet: store.packet, recorder: store.recorder)
            }

            Spacer()
            status
        }
        .textFieldStyle(.roundedBorder)
        .padding()
        .background(.bar)
        .onAppear {
            loadSavedPassword()
            autoConnectIfReady()
        }
        .onChange(of: host) { _, _ in loadSavedPassword() }
        .onChange(of: username) { _, _ in loadSavedPassword() }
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

    private var buttonTitle: String {
        if store.isReconnectPending { return "Cancel" }
        return isIdle ? "Connect" : "Disconnect"
    }

    private func toggleConnection() {
        if store.isReconnectPending || !isIdle {
            store.disconnect()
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

private extension View {
    /// No autocorrection or auto-capitals. The keyboard options exist only on iPadOS/iOS.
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
