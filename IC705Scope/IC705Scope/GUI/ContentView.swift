// GUI LAYER
// Main screen: connection bar, tuning panel, scope.

import SwiftUI

struct ContentView: View {
    @StateObject private var store = RadioStore()

    var body: some View {
        VStack(spacing: 0) {
            ConnectionBar(store: store)
            Divider()
            TuningPanel(store: store)
            Divider()
            ScopePanel(scope: store.scope)
        }
        .background(Color.black)
    }
}

#Preview {
    ContentView()
}
