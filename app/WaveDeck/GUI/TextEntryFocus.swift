// GUI LAYER
//
// Whether any text field is being typed in, so that the keyboard map (ContentView) leaves
// keys such as "." (reference level up), "," or letters to the field. Each field reports
// its own focus with .reportsTextEditing(), which works wherever the field is shown: in the
// connection pop-up, in the iPad's Packet panel or in a sheet. A focus binding passed down
// from ContentView did not, since a pop-up has a focus scope of its own.

import SwiftUI

@MainActor
final class TextEntryFocus {
    static let shared = TextEntryFocus()

    private var editing: Set<UUID> = []

    /// A text field has keyboard focus.
    var isEditing: Bool { !editing.isEmpty }

    func began(_ id: UUID) { editing.insert(id) }
    func ended(_ id: UUID) { editing.remove(id) }
}

private struct ReportsTextEditing: ViewModifier {
    @FocusState private var focused: Bool
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .onChange(of: focused) { _, now in
                if now { TextEntryFocus.shared.began(id) } else { TextEntryFocus.shared.ended(id) }
            }
            .onDisappear { TextEntryFocus.shared.ended(id) }     // e.g. the pop-up closed
    }
}

extension View {
    /// Tells the keyboard map that this text field is being typed in while it has focus.
    func reportsTextEditing() -> some View {
        modifier(ReportsTextEditing())
    }
}
