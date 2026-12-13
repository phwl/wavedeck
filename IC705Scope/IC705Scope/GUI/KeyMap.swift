// GUI LAYER
//
// Keyboard map: which key (with modifiers) runs which GUI command.
// Change the keys in the app (keyboard button in the connection bar); they are saved
// between launches. To add a command: add a case to KeyCommand with a title, group
// and default key, then handle it in ContentView.perform(_:).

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

    var title: String {
        switch self {
        case .stepCoarser: return "Digit selector left (coarser)"
        case .stepFiner: return "Digit selector right (finer)"
        case .tuneUp: return "Selected digit up"
        case .tuneDown: return "Selected digit down"
        case .bandUp: return "Next band up"
        case .bandDown: return "Next band down"
        case .modeNext: return "Next mode"
        case .modePrevious: return "Previous mode"
        case .filterNext: return "Next filter"
        case .preampNext: return "Preamp (OFF / P.AMP1 / P.AMP2)"
        case .attenuatorToggle: return "Attenuator on / off"
        case .agcNext: return "AGC speed (FAST / MID / SLOW)"
        case .nbToggle: return "Noise blanker on / off"
        case .nrToggle: return "Noise reduction on / off"
        case .ritToggle: return "RIT on / off"
        case .ritUp: return "RIT offset up"
        case .ritDown: return "RIT offset down"
        case .ritClear: return "RIT offset clear"
        case .dataToggle: return "DATA mode on / off"
        case .duplexNext: return "Duplex (SIMP / DUP− / DUP+)"
        case .toneToggle: return "Repeater tone on / off"
        case .spanWider: return "Wider span"
        case .spanNarrower: return "Narrower span"
        case .refUp: return "Reference level up"
        case .refDown: return "Reference level down"
        case .scopeModeToggle: return "Centre / fixed scope"
        case .pauseToggle: return "Pause / resume display"
        case .muteToggle: return "Mute / unmute audio"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .ptt: return "Push to talk (hold)"
        case .connectToggle: return "Connect / disconnect"
        }
    }

    var group: String {
        switch self {
        case .stepCoarser, .stepFiner, .tuneUp, .tuneDown, .bandUp, .bandDown,
             .modeNext, .modePrevious, .filterNext: return "Tuning"
        case .preampNext, .attenuatorToggle, .agcNext, .nbToggle, .nrToggle,
             .ritToggle, .ritUp, .ritDown, .ritClear, .dataToggle,
             .duplexNext, .toneToggle: return "Receiver"
        case .spanWider, .spanNarrower, .refUp, .refDown, .scopeModeToggle, .pauseToggle: return "Scope"
        case .muteToggle, .volumeUp, .volumeDown: return "Audio"
        case .ptt: return "Transmit"
        case .connectToggle: return "Connection"
        }
    }

    /// Whether holding the key repeats the command.
    var repeats: Bool {
        switch self {
        case .tuneUp, .tuneDown, .refUp, .refDown, .volumeUp, .volumeDown, .ritUp, .ritDown: return true
        default: return false
        }
    }

    var defaultBinding: KeyBinding? {
        switch self {
        // h/l tune the selected digit, k/j move the digit selector.
        case .tuneUp: return KeyBinding("l")
        case .tuneDown: return KeyBinding("h")
        case .stepCoarser: return KeyBinding("k")
        case .stepFiner: return KeyBinding("j")
        case .bandUp: return KeyBinding(.upArrow)
        case .bandDown: return KeyBinding(.downArrow)
        case .modeNext: return KeyBinding("m")
        case .modePrevious: return KeyBinding("m", .shift)
        case .filterNext: return KeyBinding("f")
        case .agcNext: return KeyBinding("g")
        case .nbToggle: return KeyBinding("b")
        case .nrToggle: return KeyBinding("n")
        case .ritToggle: return KeyBinding("r")
        case .ritUp: return KeyBinding("]")
        case .ritDown: return KeyBinding("[")
        case .ritClear: return KeyBinding("r", .shift)
        case .dataToggle: return KeyBinding("d")
        case .preampNext, .attenuatorToggle, .toneToggle: return nil   // assign in the keyboard sheet
        case .duplexNext: return KeyBinding("u")
        case .spanWider: return KeyBinding(.rightArrow)
        case .spanNarrower: return KeyBinding(.leftArrow)
        case .refUp: return KeyBinding(".")
        case .refDown: return KeyBinding(",")
        case .scopeModeToggle: return KeyBinding("c")
        case .pauseToggle: return KeyBinding("p")
        case .muteToggle: return KeyBinding("s")
        case .volumeUp: return KeyBinding(.upArrow, .shift)
        case .volumeDown: return KeyBinding(.downArrow, .shift)
        case .ptt: return KeyBinding(.space)
        case .connectToggle: return KeyBinding("k", .command)
        }
    }

    static let groups = ["Tuning", "Receiver", "Scope", "Audio", "Transmit", "Connection"]
}

/// One key plus modifiers, stored as text so it can be saved.
struct KeyBinding: Codable, Hashable {
    var key: String
    var modifiers: Int

    static let usedModifiers: EventModifiers = [.shift, .control, .option, .command]

    init(_ key: KeyEquivalent, _ modifiers: EventModifiers = []) {
        self.key = String(key.character).lowercased()
        self.modifiers = modifiers.intersection(Self.usedModifiers).rawValue
    }

    init(press: KeyPress) {
        self.init(press.key, press.modifiers)
    }

    /// e.g. "⇧↑", "⌘K", "Space"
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
        for (equivalent, name) in names where String(equivalent.character).lowercased() == key {
            return name
        }
        return key.uppercased()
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
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            bindings = Self.defaults()
            return
        }
        var map: [KeyCommand: KeyBinding] = [:]
        for command in KeyCommand.allCases {
            if saved.known.contains(command.rawValue) {
                if let binding = saved.bindings[command.rawValue] { map[command] = binding }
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
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
