// GUI LAYER
// Frequency readout with Icom-style step selection, − / + buttons, RIT, VFO / split, MEM and
// BSR, repeater (FM and DV), DATA and mode selection. One line on a wide window; on a narrow
// one the frequency and the mode menu share the first line and the rest wraps below it (FlowRow).

import SwiftUI

struct TuningPanel: View {
    @ObservedObject var store: RadioStore
    @Environment(\.narrowLayout) private var narrow

    var body: some View {
        Group {
            if narrow {
                twoLines
            } else {
                // The widest arrangement that fits: one line with mode buttons, one line with
                // the mode menu, or the two lines used in narrow windows.
                ViewThatFits(in: .horizontal) {
                    oneLine(modeButtons: true)
                    oneLine(modeButtons: false)
                    twoLines
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .disabled(!store.rig.isConnected)
    }

    private func oneLine(modeButtons: Bool) -> some View {
        HStack(spacing: 14) {
            frequency
            stepText
            RITControl(store: store)
            Spacer(minLength: 0)
            radioButtons
            if modeButtons {
                modePicker.pickerStyle(.segmented).fixedSize()
            } else {
                modeMenu
            }
        }
    }

    /// The frequency and the mode on the first line, never cut off, and the other controls
    /// wrapping below.
    private var twoLines: some View {
        VStack(alignment: .leading, spacing: 6) {
            FlowRow(spacing: 14) {                     // the mode goes below only if there is no room
                frequency
                stepText
                modeMenu
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FlowRow(spacing: 12) {
                RITControl(store: store)
                radioButtons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// − , the frequency display and + .
    private var frequency: some View {
        HStack(spacing: 14) {
            stepButton(title: "−", steps: -1)
            FrequencyDisplay(hz: store.rig.frequencyHz, stepHz: $store.stepHz,
                             onTune: { steps in store.tune(steps: steps) },
                             color: store.rig.transmitting ? .red : .primary)
            stepButton(title: "+", steps: 1)
        }
        .fixedSize()
    }

    private var stepText: some View {
        Text("Step \(Self.stepLabel(store.stepHz))")
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    /// VFO, the memories and band stacking registers, the repeater (FM and DV) and DATA.
    private var radioButtons: some View {
        HStack(spacing: 8) {
            VFOControl(store: store)
            MemoryButtons(store: store)
            if store.rig.usesRepeater {
                RepeaterControl(store: store)
            }
            DataModeChip(store: store)
        }
        .fixedSize()
    }

    private var modeMenu: some View {
        modePicker.pickerStyle(.menu).frame(minWidth: modeFieldWidth, maxWidth: modeFieldWidth)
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
