// GUI LAYER
// Address, user ID, password, connect button and status.

import SwiftUI

struct ConnectionBar: View {
    @ObservedObject var store: RadioStore

    @AppStorage("radioHost") private var host = ""
    @AppStorage("radioUser") private var username = ""
    @State private var password = ""            // not stored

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

            Button(isIdle ? "Connect" : "Disconnect", action: toggleConnection)
                .buttonStyle(.borderedProminent)
                .disabled(isIdle && (host.isEmpty || username.isEmpty))

            Spacer()
            status
        }
        .textFieldStyle(.roundedBorder)
        .padding()
        .background(.bar)
    }

    private var status: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if !store.rig.radioName.isEmpty {
                Text(store.rig.radioName).font(.headline)
            }
            Text(store.rig.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private var isIdle: Bool {
        if case .disconnected = store.rig.connection { return true }
        return false
    }

    private func toggleConnection() {
        if isIdle {
            store.connect(host: host, username: username, password: password)
        } else {
            store.disconnect()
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
