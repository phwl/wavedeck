// GUI LAYER
//
// Keyboard map: which key (with modifiers) runs which GUI command.
// Change the keys in the app (keyboard button in the connection bar); they are saved
// between launches. To add a command: add a case to KeyCommand and its row in `spec`,
// then handle it in ContentView.perform(_:).

import SwiftUI

enum KeyCommand: String, CaseIterable, Identifiable, Codable {
    // Tuning
    case stepCoarser, stepFiner, tuneUp, tuneDown, bandUp, bandDown
    case modeNext, modePrevious, filterNext
    // Receiver
    case preampNext, attenuatorToggle, agcNext, nbToggle, nrToggle
    case ritToggle, ritUp, ritDown, ritClear, dataToggle
    case duplexNext, toneToggle
    // Scope
    case spanWider, spanNarrower, refUp, refDown, scopeModeToggle, pauseToggle
    // Audio
    case muteToggle, volumeUp, volumeDown
    // Transmit
    case ptt
    // Connection
    case connectToggle

    var id: String { rawValue }

    var title: String { spec.title }
    var group: String { spec.group }
    /// Whether holding the key repeats the command.
    var repeats: Bool { spec.repeats }
    var defaultBinding: KeyBinding? { spec.key }

    /// Everything about a command in one row: title, group, default key, and whether
    /// holding the key repeats it. No default key: assign one in the keyboard sheet.
    private struct Spec {
        let title: String
        let group: String
        let key: KeyBinding?
        var repeats = false
    }

    private static let tuning = "Tuning", receiver = "Receiver", scope = "Scope",
                       audio = "Audio", transmit = "Transmit", connection = "Connection"

    private var spec: Spec {
        switch self {
        // h/l tune the selected digit, k/j move the digit selector.
        case .stepCoarser: return Spec(title: "Digit selector left (coarser)", group: Self.tuning, key: KeyBinding("k"))
        case .stepFiner: return Spec(title: "Digit selector right (finer)", group: Self.tuning, key: KeyBinding("j"))
        case .tuneUp: return Spec(title: "Selected digit up", group: Self.tuning, key: KeyBinding("l"), repeats: true)
        case .tuneDown: return Spec(title: "Selected digit down", group: Self.tuning, key: KeyBinding("h"), repeats: true)
        case .bandUp: return Spec(title: "Next band up", group: Self.tuning, key: KeyBinding(.upArrow))
        case .bandDown: return Spec(title: "Next band down", group: Self.tuning, key: KeyBinding(.downArrow))
        case .modeNext: return Spec(title: "Next mode", group: Self.tuning, key: KeyBinding("m"))
        case .modePrevious: return Spec(title: "Previous mode", group: Self.tuning, key: KeyBinding("M"))
        case .filterNext: return Spec(title: "Next filter", group: Self.tuning, key: KeyBinding("f"))

        case .preampNext: return Spec(title: "Preamp (OFF / P.AMP1 / P.AMP2; on or off on 2 m and 70 cm)", group: Self.receiver, key: nil)
        case .attenuatorToggle: return Spec(title: "Attenuator on / off", group: Self.receiver, key: nil)
        case .agcNext: return Spec(title: "AGC speed (FAST / MID / SLOW)", group: Self.receiver, key: KeyBinding("g"))
        case .nbToggle: return Spec(title: "Noise blanker on / off", group: Self.receiver, key: KeyBinding("b"))
        case .nrToggle: return Spec(title: "Noise reduction on / off", group: Self.receiver, key: KeyBinding("n"))
        case .ritToggle: return Spec(title: "RIT on / off", group: Self.receiver, key: KeyBinding("r"))
        case .ritUp: return Spec(title: "RIT offset up", group: Self.receiver, key: KeyBinding("]"), repeats: true)
        case .ritDown: return Spec(title: "RIT offset down", group: Self.receiver, key: KeyBinding("["), repeats: true)
        case .ritClear: return Spec(title: "RIT offset clear", group: Self.receiver, key: KeyBinding("R"))
        case .dataToggle: return Spec(title: "DATA mode on / off", group: Self.receiver, key: KeyBinding("d"))
        case .duplexNext: return Spec(title: "Duplex (SIMP / DUP− / DUP+)", group: Self.receiver, key: KeyBinding("u"))
        case .toneToggle: return Spec(title: "Repeater tone on / off", group: Self.receiver, key: nil)

        case .spanWider: return Spec(title: "Wider span", group: Self.scope, key: KeyBinding(.rightArrow))
        case .spanNarrower: return Spec(title: "Narrower span", group: Self.scope, key: KeyBinding(.leftArrow))
        case .refUp: return Spec(title: "Reference level up", group: Self.scope, key: KeyBinding("."), repeats: true)
        case .refDown: return Spec(title: "Reference level down", group: Self.scope, key: KeyBinding(","), repeats: true)
        case .scopeModeToggle: return Spec(title: "Centre / fixed scope", group: Self.scope, key: KeyBinding("c"))
        case .pauseToggle: return Spec(title: "Pause / resume display", group: Self.scope, key: KeyBinding("p"))

        case .muteToggle: return Spec(title: "Mute / unmute audio", group: Self.audio, key: KeyBinding("s"))
        case .volumeUp: return Spec(title: "Volume up", group: Self.audio, key: KeyBinding(.upArrow, .shift), repeats: true)
        case .volumeDown: return Spec(title: "Volume down", group: Self.audio, key: KeyBinding(.downArrow, .shift), repeats: true)

        case .ptt: return Spec(title: "Push to talk (hold)", group: Self.transmit, key: KeyBinding(.space))
        case .connectToggle: return Spec(title: "Connect / disconnect", group: Self.connection, key: KeyBinding("k", .command))
        }
    }

    static let groups = [tuning, receiver, scope, audio, transmit, connection]
}

/// One key plus modifiers, stored as text so it can be saved.
/// Letters are case-sensitive: "m" and "M" are different keys, and for a letter the Shift key
/// is carried by its case rather than by a modifier, so ⇧M and "M" are the same binding.
struct KeyBinding: Codable, Hashable {
    var key: String
    var modifiers: Int

    static let usedModifiers: EventModifiers = [.shift, .control, .option, .command]

    init(_ key: KeyEquivalent, _ modifiers: EventModifiers = []) {
        self.init(text: String(key.character), modifiers: modifiers.intersection(Self.usedModifiers))
    }

    private init(text: String, modifiers: EventModifiers) {
        var modifiers = modifiers
        var text = text
        if Self.isLetter(text) {
            if modifiers.contains(.shift) { text = text.uppercased() }
            modifiers.remove(.shift)
        }
        self.key = text
        self.modifiers = modifiers.rawValue
    }

    /// The same binding in the current form (bindings saved by earlier versions stored
    /// letters in lower case, with Shift as a modifier).
    var normalized: KeyBinding {
        KeyBinding(text: key, modifiers: EventModifiers(rawValue: modifiers))
    }

    private static func isLetter(_ text: String) -> Bool {
        text.count == 1 && text.lowercased() != text.uppercased()
    }

    init(press: KeyPress) {
        self.init(press.key, press.modifiers)
    }

    /// e.g. "⇧↑", "⌘k", "M", "Space"
    var label: String {
        let m = EventModifiers(rawValue: modifiers)
        var text = ""
        if m.contains(.control) { text += "⌃" }
        if m.contains(.option) { text += "⌥" }
        if m.contains(.shift) { text += "⇧" }
        if m.contains(.command) { text += "⌘" }
        return text + Self.keyName(key)
    }

    private static func keyName(_ key: String) -> String {
        let names: [(KeyEquivalent, String)] = [
            (.upArrow, "↑"), (.downArrow, "↓"), (.leftArrow, "←"), (.rightArrow, "→"),
            (.space, "Space"), (.return, "Return"), (.tab, "Tab"), (.escape, "Esc"),
            (.delete, "Delete"), (.deleteForward, "Fwd Delete"), (.home, "Home"), (.end, "End"),
            (.pageUp, "Page Up"), (.pageDown, "Page Down"), (.clear, "Clear")
        ]
        for (equivalent, name) in names where String(equivalent.character) == key {
            return name
        }
        return key
    }
}

@MainActor
final class KeyMap: ObservableObject {

    @Published private(set) var bindings: [KeyCommand: KeyBinding] = [:]

    private let storageKey = "keyMap"

    /// What is saved: the bindings, plus which commands existed when saved, so commands
    /// added in later versions get their default keys.
    private struct Saved: Codable {
        var bindings: [String: KeyBinding]
        var known: [String]
    }

    init() {
        load()
    }

    func binding(for command: KeyCommand) -> KeyBinding? {
        bindings[command]
    }

    func command(for press: KeyPress) -> KeyCommand? {
        let pressed = KeyBinding(press: press)
        return bindings.first { $0.value == pressed }?.key
    }

    /// Gives `binding` to `command`, taking it away from any other command. nil = no key.
    func assign(_ binding: KeyBinding?, to command: KeyCommand) {
        if let binding {
            for (other, existing) in bindings where existing == binding && other != command {
                bindings[other] = nil
            }
        }
        bindings[command] = binding
        save()
    }

    func resetToDefaults() {
        bindings = Self.defaults()
        save()
    }

    // MARK: Storage

    private static func defaults() -> [KeyCommand: KeyBinding] {
        var map: [KeyCommand: KeyBinding] = [:]
        for command in KeyCommand.allCases {
            if let binding = command.defaultBinding { map[command] = binding }
        }
        return map
    }

    private func load() {
        guard let saved = Stored.decoded(Saved.self, storageKey) else {
            bindings = Self.defaults()
            return
        }
        var map: [KeyCommand: KeyBinding] = [:]
        for command in KeyCommand.allCases {
            if saved.known.contains(command.rawValue) {
                if let binding = saved.bindings[command.rawValue] { map[command] = binding.normalized }
            } else if let binding = command.defaultBinding, !map.values.contains(binding) {
                map[command] = binding                     // new command: default key
            }
        }
        bindings = map
    }

    private func save() {
        let saved = Saved(
            bindings: Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value) }),
            known: KeyCommand.allCases.map(\.rawValue))
        Stored.encode(saved, storageKey)
    }
}
