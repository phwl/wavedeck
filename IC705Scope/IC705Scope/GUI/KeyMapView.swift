// GUI LAYER
// Settings sheet for the keyboard map: click a command's key, then press the new key.

import SwiftUI

struct KeyMapView: View {
    @ObservedObject var keyMap: KeyMap
    @Environment(\.dismiss) private var dismiss

    @State private var recording: KeyCommand?
    @FocusState private var captureFocus: Bool

    var body: some View {
        NavigationStack {
            List {
                ForEach(KeyCommand.groups, id: \.self) { group in
                    Section(group) {
                        ForEach(KeyCommand.allCases.filter { $0.group == group }) { command in
                            row(for: command)
                        }
                    }
                }
            }
            .navigationTitle("Keyboard")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset to defaults") { keyMap.resetToDefaults() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .overlay {
                if let recording { capturePanel(for: recording) }
            }
        }
        .frame(minWidth: 460, minHeight: 520)
        .focusable()
        .focused($captureFocus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in capture(press) }
    }

    private func row(for command: KeyCommand) -> some View {
        HStack {
            Text(command.title)
            Spacer()
            Button(keyMap.binding(for: command)?.label ?? "—") {
                recording = command
                captureFocus = true
            }
            .buttonStyle(.bordered)
            .font(.body.monospaced())
            .frame(minWidth: 90, alignment: .trailing)

            Button {
                keyMap.assign(nil, to: command)
            } label: {
                Image(systemName: "xmark.circle")
            }
            .buttonStyle(.borderless)
            .disabled(keyMap.binding(for: command) == nil)
            .help("Remove this key")
        }
    }

    private func capturePanel(for command: KeyCommand) -> some View {
        VStack(spacing: 10) {
            Text("Press a key for")
                .foregroundStyle(.secondary)
            Text(command.title)
                .font(.headline)
            Text("Modifiers (⇧ ⌃ ⌥ ⌘) can be included. Esc cancels.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Cancel") { recording = nil }
                .buttonStyle(.bordered)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 12).fill(.regularMaterial))
        .shadow(radius: 10)
    }

    private func capture(_ press: KeyPress) -> KeyPress.Result {
        guard let command = recording else { return .ignored }
        if press.key == .escape && press.modifiers.intersection(KeyBinding.usedModifiers).isEmpty {
            recording = nil
            return .handled
        }
        keyMap.assign(KeyBinding(press: press), to: command)
        recording = nil
        return .handled
    }
}
