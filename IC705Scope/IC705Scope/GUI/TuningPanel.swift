// GUI LAYER
// Frequency readout with Icom-style step selection, − / + buttons, RIT, DATA and mode selection.

import SwiftUI

struct TuningPanel: View {
    @ObservedObject var store: RadioStore

    /// Tuning step in Hz, chosen by tapping a digit (shared with the scope via the same key).
    @AppStorage("tuningStep") private var stepHz = RigProfile.ic705.defaultTuningStep

    var body: some View {
        HStack(spacing: 14) {
            stepButton(title: "−", steps: -1)

            FrequencyDisplay(hz: store.rig.frequencyHz, stepHz: $stepHz,
                             onTune: { steps in store.tune(steps: steps, stepHz: stepHz) },
                             color: store.rig.transmitting ? .red : .primary)

            stepButton(title: "+", steps: 1)

            Text("Step \(Self.stepLabel(stepHz))")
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
            store.tune(steps: steps, stepHz: stepHz)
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
        Binding(
            // Never nil (see ReceiverPanel.filterBinding); disabled until the radio reports.
            get: { store.rig.mode ?? store.profile.modes.first },
            set: { newValue in
                guard let mode = newValue, let current = store.rig.mode, mode != current else { return }
                store.setMode(mode)
            })
    }

    /// 10 -> "10 Hz", 1000 -> "1 kHz", 1000000 -> "1 MHz"
    static func stepLabel(_ hz: Int) -> String {
        if hz >= 1_000_000 { return "\(hz / 1_000_000) MHz" }
        if hz >= 1_000 { return "\(hz / 1_000) kHz" }
        return "\(hz) Hz"
    }
}
