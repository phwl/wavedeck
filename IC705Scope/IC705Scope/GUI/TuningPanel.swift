// GUI LAYER
// Frequency readout, tuning steps and mode selection.

import SwiftUI

struct TuningPanel: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        HStack(spacing: 20) {
            Text(Self.format(store.rig.frequencyHz))
                .font(.system(size: 34, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .frame(minWidth: 260, alignment: .leading)

            tuningButtons

            Spacer()

            Picker("Mode", selection: modeBinding) {
                ForEach(store.profile.modes, id: \.self) { mode in
                    Text(mode.name).tag(Optional(mode))
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 560)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .disabled(!store.rig.isConnected)
    }

    private var tuningButtons: some View {
        HStack(spacing: 6) {
            ForEach(Array(store.profile.tuningSteps.reversed()), id: \.self) { step in
                Button("−\(Self.stepLabel(step))") { store.tune(by: -step) }
            }
            ForEach(store.profile.tuningSteps, id: \.self) { step in
                Button("+\(Self.stepLabel(step))") { store.tune(by: step) }
            }
        }
        .buttonStyle(.bordered)
        .font(.callout.monospacedDigit())
    }

    /// Reading shows the radio's mode; choosing sends a set-mode command.
    private var modeBinding: Binding<OperatingMode?> {
        Binding(
            get: { store.rig.mode },
            set: { if let mode = $0 { store.setMode(mode) } })
    }

    /// 14074000 -> "14.074.000"
    static func format(_ hz: Int?) -> String {
        guard let hz, hz > 0 else { return "—.———.———" }
        return String(format: "%d.%03d.%03d", hz / 1_000_000, (hz / 1_000) % 1_000, hz % 1_000)
    }

    static func stepLabel(_ hz: Int) -> String {
        hz >= 1_000 ? "\(hz / 1_000)k" : "\(hz)"
    }
}
