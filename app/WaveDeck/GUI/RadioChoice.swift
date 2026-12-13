// GUI LAYER
//
// The selection for a picker that shows a setting reported by the radio.
//
// Two rules, which together stopped the "Publishing changes from within view updates"
// loop and the hang it caused:
//   - a picker is never given nil (SwiftUI warns on every redraw): until the radio has
//     reported a value, `fallback` is shown (and the picker should be disabled);
//   - `set` runs only for a real change by the user, never for the value already shown.
// Every picker of a radio setting uses this, so none can miss either rule.

import SwiftUI

@MainActor
func radioChoice<T: Equatable & Sendable>(_ current: T?, fallback: T?,
                                          set: @escaping @MainActor @Sendable (T) -> Void) -> Binding<T?> {
    Binding(
        get: { current ?? fallback },
        set: { newValue in
            guard let newValue, let current, newValue != current else { return }
            set(newValue)
        })
}
