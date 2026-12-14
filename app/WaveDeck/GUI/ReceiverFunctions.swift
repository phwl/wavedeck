// GUI LAYER
// Receiver function buttons (P.AMP, ATT, AGC, NB, NR), the DATA switch and the RIT control.
// Each button shows the radio's state (lit = on) and sends one command when tapped.

import SwiftUI

/// A small button that is lit while its function is on, like a key on the radio's front panel.
struct FunctionChip: View {
    let title: String
    let isOn: Bool
    var help: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold).monospaced())
                .lineLimit(1)
                .frame(minWidth: 34)
        }
        .buttonStyle(.bordered)
        .tint(isOn ? .accentColor : .secondary)
        .opacity(isOn ? 1 : 0.75)
        .help(help)
        .accessibilityValue(Text(isOn ? "On" : "Off"))
    }
}

/// P.AMP, ATT, AGC, NB and NR.
struct ReceiverFunctionsRow: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        let rig = store.rig
        HStack(spacing: 6) {
            FunctionChip(title: store.profile.preampTitle(rig.functions[.preamp] ?? 0, atHz: rig.frequencyHz),
                         isOn: rig.isOn(.preamp), help: preampHelp) { store.cyclePreamp() }
            FunctionChip(title: "ATT", isOn: rig.isOn(.attenuator),
                         help: "Attenuator (\(store.profile.attenuatorDB) dB)") { store.toggleFunction(.attenuator) }
            FunctionChip(title: "AGC-\(rig.agc.map { String($0.name.prefix(1)) } ?? "–")", isOn: rig.agc != nil,
                         help: "AGC speed: FAST, MID, SLOW") { store.cycleAGC() }
            FunctionChip(title: "NB", isOn: rig.isOn(.noiseBlanker),
                         help: "Noise blanker") { store.toggleFunction(.noiseBlanker) }
            FunctionChip(title: "NR", isOn: rig.isOn(.noiseReduction),
                         help: "Noise reduction") { store.toggleFunction(.noiseReduction) }
        }
        .fixedSize()
    }

    /// 2 m and 70 cm have one preamp, shown simply as P.AMP.
    private var singlePreamp: Bool {
        store.profile.preampLevels(atHz: store.rig.frequencyHz).count <= 2
    }

    private var preampHelp: String {
        let steps = singlePreamp ? "Preamp: OFF or ON (one preamp on this band)" : "Preamp: OFF, P.AMP1, P.AMP2"
        return store.profile.externalPreampFlag != 0
            ? steps + ". An external preamp (EXT) is switched on the radio and left as it is." : steps
    }
}

/// DATA on/off (USB-D, LSB-D, ...), shown beside the mode.
struct DataModeChip: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        FunctionChip(title: "DATA", isOn: store.rig.dataMode == true,
                     help: "Data mode (for FT8 and other digital modes)") {
            store.setDataMode(!(store.rig.dataMode ?? false))
        }
        .fixedSize()
    }
}

/// RIT on/off, the offset, and − / + / CLR. A compact form (button and offset only)
/// is used when the row is short of room.
struct RITControl: View {
    @ObservedObject var store: RadioStore
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            FunctionChip(title: "RIT", isOn: store.rig.isOn(.rit),
                         help: "Receive incremental tuning") { store.toggleFunction(.rit) }
            if !compact {
                stepButton("−", steps: -1)
            }
            Text(Self.offsetLabel(store.rig.ritOffsetHz))
                .font(.callout.monospacedDigit())
                .foregroundStyle(store.rig.isOn(.rit) ? Color.primary : Color.secondary)
                .frame(width: 64, alignment: .center)
            if !compact {
                stepButton("+", steps: 1)
                Button("CLR") { store.clearRIT() }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                    .help("Set the RIT offset to zero")
            }
        }
        .fixedSize()
    }

    private func stepButton(_ title: String, steps: Int) -> some View {
        Button(title) { store.adjustRIT(steps: steps) }
            .font(.callout.weight(.semibold))
            .buttonStyle(.bordered)
            .buttonRepeatBehavior(.enabled)
    }

    /// 120 -> "+0.120", -1500 -> "−1.500" (kHz, as on the radio); nil -> "—".
    static func offsetLabel(_ hz: Int?) -> String {
        guard let hz else { return "—" }
        let sign = hz < 0 ? "−" : "+"
        return sign + String(format: "%.3f", Double(abs(hz)) / 1000)
    }
}
