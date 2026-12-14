// GUI LAYER
// Repeater settings for FM and DV: duplex (SIMP / DUP− / DUP+), offset, TONE / TSQL and
// the CTCSS tone. Shown in the tuning row as one button; the settings open in a popover.

import SwiftUI

struct RepeaterControl: View {
    @ObservedObject var store: RadioStore
    @State private var showingSettings = false

    var body: some View {
        Button {
            store.refreshRepeater()
            showingSettings = true
        } label: {
            Text(summary)
                .font(.caption.weight(.semibold).monospaced())
                .lineLimit(1)
        }
        .buttonStyle(.bordered)
        .tint(isShifted ? .accentColor : .secondary)
        .help("Repeater: duplex, offset and tone")
        .fixedSize()
        .popover(isPresented: $showingSettings, arrowEdge: .bottom) {
            RepeaterSettings(store: store)
        }
    }

    private var isShifted: Bool {
        store.rig.duplex == .minus || store.rig.duplex == .plus
    }

    /// e.g. "DUP− 0.600  T 91.5", "SIMP", "DUP+ 5.000  TSQL 123.0".
    private var summary: String {
        let rig = store.rig
        var parts = [rig.duplex?.name ?? "DUP"]
        if isShifted, let hz = rig.duplexOffsetHz { parts.append(Self.offsetLabel(hz)) }
        if rig.isOn(.toneSquelch) {
            parts.append("TSQL " + Self.toneLabel(rig.toneTenths))
        } else if rig.isOn(.repeaterTone) {
            parts.append("T " + Self.toneLabel(rig.toneTenths))
        }
        return parts.joined(separator: "  ")
    }

    /// 600000 -> "0.600" (MHz, as the radio shows it).
    static func offsetLabel(_ hz: Int) -> String {
        String(format: "%.3f", Double(hz) / 1_000_000)
    }

    /// 885 -> "88.5"; nil -> "—".
    static func toneLabel(_ tenths: Int?) -> String {
        guard let tenths else { return "—" }
        return String(format: "%.1f", Double(tenths) / 10)
    }
}

/// The popover: shift, offset, tone on/off and tone frequency.
private struct RepeaterSettings: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        let rig = store.rig
        VStack(alignment: .leading, spacing: 14) {
            Text("Repeater").font(.headline)

            // Plain buttons rather than a Picker, so an unknown or split setting never
            // leaves a picker with an invalid selection.
            HStack(spacing: 6) {
                ForEach(Duplex.choices, id: \.self) { duplex in
                    FunctionChip(title: duplex.name, isOn: isSelected(duplex)) {
                        store.setDuplex(duplex)
                    }
                }
            }

            HStack(spacing: 10) {
                Text("Offset").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                Menu {
                    ForEach(store.profile.duplexOffsets, id: \.self) { hz in
                        Button {
                            store.setDuplexOffset(hz)
                        } label: {
                            menuItem(RepeaterControl.offsetLabel(hz) + " MHz", checked: rig.duplexOffsetHz == hz)
                        }
                    }
                } label: {
                    Text(rig.duplexOffsetHz.map { RepeaterControl.offsetLabel($0) + " MHz" } ?? "—")
                        .monospacedDigit()
                        .frame(minWidth: 90, alignment: .leading)
                }
                .fixedSize()
            }

            HStack(spacing: 10) {
                Text("Tone").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                FunctionChip(title: "TONE", isOn: rig.isOn(.repeaterTone),
                             help: "Send the CTCSS tone (to open the repeater)") {
                    store.toggleFunction(.repeaterTone)
                }
                FunctionChip(title: "TSQL", isOn: rig.isOn(.toneSquelch),
                             help: "Tone squelch: send the tone and only open on it") {
                    store.toggleFunction(.toneSquelch)
                }
                Menu {
                    ForEach(store.profile.ctcssTones, id: \.self) { tenths in
                        Button {
                            store.setToneFrequency(tenths: tenths)
                        } label: {
                            menuItem(RepeaterControl.toneLabel(tenths) + " Hz", checked: rig.toneTenths == tenths)
                        }
                    }
                } label: {
                    Text(RepeaterControl.toneLabel(rig.toneTenths) + " Hz")
                        .monospacedDigit()
                        .frame(minWidth: 70, alignment: .leading)
                }
                .fixedSize()
            }

            Text("The radio transmits on the receive frequency shifted by the offset (DUP− below, DUP+ above).")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 340)
        .disabled(!store.rig.isConnected)
    }

    @ViewBuilder
    private func menuItem(_ text: String, checked: Bool) -> some View {
        if checked {
            Label(text, systemImage: "checkmark")
        } else {
            Text(text)
        }
    }

    private func isSelected(_ duplex: Duplex) -> Bool {
        let current = store.rig.duplex == .splitOff ? .simplex : store.rig.duplex
        return current == duplex
    }
}
