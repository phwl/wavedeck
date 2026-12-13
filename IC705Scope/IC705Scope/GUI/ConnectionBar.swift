// GUI LAYER
// Address, user ID, password, connect button and status.

import SwiftUI

struct ConnectionBar: View {
    @ObservedObject var store: RadioStore

    @AppStorage("radioHost") private var host = ""
    @AppStorage("radioUser") private var username = ""
    @AppStorage("rememberPassword") private var rememberPassword = true
    @State private var password = ""            // kept in the Keychain, not in settings

    var body: some View {
        HStack(spacing: 12) {
            TextField("Radio IP address", text: $host)
                .plainTextEntry(numeric: true)
                .frame(maxWidth: 180)
            TextField("Network user ID", text: $username)
                .plainTextEntry()
                .frame(maxWidth: 160)
            SecureField("Password", text: $password)
                .frame(maxWidth: 160)
                .onSubmit(connectIfIdle)            // Return connects
            Toggle("Remember", isOn: $rememberPassword)
                .fixedSize()

            Button(isIdle ? "Connect" : "Disconnect", action: toggleConnection)
                .buttonStyle(.borderedProminent)
                .disabled(isIdle && (host.isEmpty || username.isEmpty))

            Spacer()
            status
        }
        .textFieldStyle(.roundedBorder)
        .padding()
        .background(.bar)
        .onAppear(perform: loadSavedPassword)
        .onChange(of: host) { _, _ in loadSavedPassword() }
        .onChange(of: username) { _, _ in loadSavedPassword() }
    }

    private var status: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if !store.rig.radioName.isEmpty {
                Text(store.rig.radioName).font(.headline)
            }
            Text(store.rig.statusText)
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

    private func toggleConnection() {
        if isIdle {
            connectIfIdle()
        } else {
            store.disconnect()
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
