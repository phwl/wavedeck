// GUI LAYER
// VFO A / B, A=B, A<->B and split, shown in the tuning row as one button whose settings
// open in a popover (like RepeaterControl). In split the radio receives on the VFO shown
// and transmits on the other one.

import SwiftUI

struct VFOControl: View {
    @ObservedObject var store: RadioStore
    @State private var showingSettings = false

    var body: some View {
        Button {
            store.refreshVFO()
            showingSettings = true
        } label: {
            Text(summary)
                .font(.caption.weight(.semibold).monospaced())
                .lineLimit(1)
        }
        .buttonStyle(.bordered)
        .tint(store.rig.split || store.rig.memoryMode ? .accentColor : .secondary)
        .help("VFO A / B, A=B and split")
        .fixedSize()
        .popover(isPresented: $showingSettings, arrowEdge: .bottom) {
            VFOSettings(store: store)
        }
    }

    /// "VFO", "VFO A", "SPLIT 14.205", "MEM 12".
    private var summary: String {
        let rig = store.rig
        if rig.memoryMode { return "MEM" + (rig.memoryChannel.map { " \($0)" } ?? "") }
        if rig.split { return "SPLIT " + (rig.otherVFOHz.map(Self.shortFrequency) ?? "") }
        return "VFO" + (rig.vfo.map { " \($0.name)" } ?? "")
    }

    /// 14_205_000 -> "14.205", 146_850_000 -> "146.850".
    static func shortFrequency(_ hz: Int) -> String {
        String(format: "%.3f", Double(hz) / 1_000_000)
    }

    /// 14_205_000 -> "14.205 000", as on the frequency display.
    static func fullFrequency(_ hz: Int) -> String {
        let khz = hz / 1_000, rest = hz % 1_000
        return String(format: "%d.%03d %03d", khz / 1_000, khz % 1_000, rest)
    }
}

private struct VFOSettings: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        let rig = store.rig
        VStack(alignment: .leading, spacing: 14) {
            Text("VFO and split").font(.headline)

            HStack(spacing: 6) {
                FunctionChip(title: "A", isOn: rig.vfo == .a && !rig.memoryMode, help: "Select VFO A") {
                    store.selectVFO(.a)
                }
                FunctionChip(title: "B", isOn: rig.vfo == .b && !rig.memoryMode, help: "Select VFO B") {
                    store.selectVFO(.b)
                }
                FunctionChip(title: "A=B", isOn: false, help: "Copy this VFO to the other one") {
                    store.equalizeVFOs()
                }
                FunctionChip(title: "A↔B", isOn: false, help: "Swap the two VFOs") {
                    store.exchangeVFOs()
                }
                if rig.memoryMode {
                    FunctionChip(title: "VFO", isOn: false, help: "Leave memory mode") {
                        store.leaveMemoryMode()
                    }
                }
            }

            HStack(spacing: 10) {
                Text("Other VFO").foregroundStyle(.secondary).frame(width: 76, alignment: .leading)
                Text(rig.otherVFOHz.map(VFOControl.fullFrequency) ?? "—")
                    .monospacedDigit()
            }

            HStack(spacing: 6) {
                Text("Split").foregroundStyle(.secondary).frame(width: 76, alignment: .leading)
                FunctionChip(title: "SPLIT", isOn: rig.split,
                             help: "Receive on this VFO, transmit on the other") {
                    store.setSplit(!rig.split)
                }
                FunctionChip(title: "UP 1", isOn: false, help: "Transmit 1 kHz up: other VFO = this + 1 kHz, split on") {
                    store.splitUp(1_000)
                }
                FunctionChip(title: "UP 5", isOn: false, help: "Transmit 5 kHz up: other VFO = this + 5 kHz, split on") {
                    store.splitUp(5_000)
                }
            }
            .disabled(rig.memoryMode)

            Text("The radio cannot report which VFO is selected, so A or B lights once chosen here. "
                 + "In split the frequency display shows the receive frequency.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 360)
        .disabled(!store.rig.isConnected)
    }
}
