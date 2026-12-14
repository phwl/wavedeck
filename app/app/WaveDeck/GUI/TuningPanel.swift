// GUI LAYER
// Frequency readout with Icom-style step selection, − / + buttons, RIT, DATA and mode selection.

import SwiftUI

struct TuningPanel: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        HStack(spacing: 14) {
            stepButton(title: "−", steps: -1)

            FrequencyDisplay(hz: store.rig.frequencyHz, stepHz: $store.stepHz,
                             onTune: { steps in store.tune(steps: steps) },
                             color: store.rig.transmitting ? .red : .primary)

            stepButton(title: "+", steps: 1)

            Text("Step \(Self.stepLabel(store.stepHz))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()

            // Full RIT control when there is room, otherwise just the button and offset.
            ViewThatFits(in: .horizontal) {
                RITControl(store: store)
                RITControl(store: store, compact: true)
            }

            Spacer(minLength: 0)

            if store.rig.usesRepeater {
                RepeaterControl(store: store)
            }
            DataModeChip(store: store)

            // A row of mode buttons when there is room, otherwise a compact menu,
            // so the mode control never wraps onto a second line.
            ViewThatFits(in: .horizontal) {
                modePicker.pickerStyle(.segmented).fixedSize()
                modePicker.pickerStyle(.menu).frame(minWidth: modeFieldWidth, maxWidth: modeFieldWidth)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .disabled(!store.rig.isConnected)
    }

    private func stepButton(title: String, steps: Int) -> some View {
        Button {
            store.tune(steps: steps)
        } label: {
            Text(title)
                .font(.title2.weight(.semibold))
                .frame(width: 28)
        }
        .buttonStyle(.bordered)
        .buttonRepeatBehavior(.enabled)          // hold to keep tuning
    }

    /// Width of the mode menu: room for the longest name ("RTTY-R") plus the menu arrows.
    private let modeFieldWidth: CGFloat = 130

    private var modePicker: some View {
        Picker("Mode", selection: modeBinding) {
            ForEach(store.profile.modes, id: \.self) { mode in
                Text(mode.name).lineLimit(1).tag(Optional(mode))
            }
        }
        .labelsHidden()
        .disabled(store.rig.mode == nil)
    }

    /// Reading shows the radio's mode; choosing sends a set-mode command.
    private var modeBinding: Binding<OperatingMode?> {
        radioChoice(store.rig.mode, fallback: store.profile.modes.first) { store.setMode($0) }
    }

    /// 10 -> "10 Hz", 1000 -> "1 kHz", 1000000 -> "1 MHz"
    static func stepLabel(_ hz: Int) -> String {
        if hz >= 1_000_000 { return "\(hz / 1_000_000) MHz" }
        if hz >= 1_000 { return "\(hz / 1_000) kHz" }
        return "\(hz) Hz"
    }
}
