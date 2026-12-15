// GUI LAYER
// Receiver DSP: Twin PBT, the auto and manual notches, and the NR and NB levels.
// AN and MN sit in the receiver row as chips; the rest opens from the DSP button.

import SwiftUI

/// AN, MN and the DSP button, for the receiver row.
struct ReceiverDSPControl: View {
    @ObservedObject var store: RadioStore
    @State private var showingSettings = false

    var body: some View {
        let rig = store.rig
        HStack(spacing: 6) {
            FunctionChip(title: "AN", isOn: rig.isOn(.autoNotch),
                         help: "Auto notch: removes steady tones (SSB and AM)") { store.toggleFunction(.autoNotch) }
            FunctionChip(title: "MN", isOn: rig.isOn(.manualNotch),
                         help: "Manual notch: position and width under DSP") { store.toggleFunction(.manualNotch) }
            Button {
                store.refreshReceiverDSP()
                showingSettings = true
            } label: {
                Text(isShifted ? "DSP*" : "DSP")
                    .font(.caption.weight(.semibold).monospaced())
                    .frame(minWidth: 34)
            }
            .buttonStyle(.bordered)
            .tint(isShifted ? .accentColor : .secondary)
            .help("Twin PBT, notch, NR and NB levels")
            .popover(isPresented: $showingSettings, arrowEdge: .bottom) {
                ReceiverDSPSettings(store: store)
            }
        }
        .fixedSize()
    }

    /// The passband is shifted or narrowed by Twin PBT.
    private var isShifted: Bool {
        [Level.pbtInner, .pbtOuter].contains { (store.rig.levels[$0] ?? Level.centre) != Level.centre }
    }
}

/// The popover.
private struct ReceiverDSPSettings: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        let rig = store.rig
        VStack(alignment: .leading, spacing: 14) {
            Text("Receiver DSP").font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Twin PBT").foregroundStyle(.secondary)
                    Spacer()
                    Button("Centre") { store.centrePassband() }
                        .controlSize(.small)
                        .help("Both PBT controls to the centre: no shift, full filter width")
                }
                CentredSlider(title: "PBT1", value: store.levelBinding(.pbtInner))
                CentredSlider(title: "PBT2", value: store.levelBinding(.pbtOuter))
                Text("Move both together to shift the passband, apart to narrow it.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Notch").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                    FunctionChip(title: "AN", isOn: rig.isOn(.autoNotch), help: "Auto notch") {
                        store.toggleFunction(.autoNotch)
                    }
                    FunctionChip(title: "MN", isOn: rig.isOn(.manualNotch), help: "Manual notch") {
                        store.toggleFunction(.manualNotch)
                    }
                    ForEach(NotchWidth.allCases, id: \.self) { width in
                        FunctionChip(title: width.name, isOn: rig.notchWidth == width,
                                     help: "Manual notch width") {
                            store.setFunction(.notchWidth, value: width.rawValue)
                        }
                    }
                }
                CentredSlider(title: "POS", value: store.levelBinding(.notchPosition))
                    .disabled(!rig.isOn(.manualNotch))
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    FunctionChip(title: "NR", isOn: rig.isOn(.noiseReduction), help: "Noise reduction") {
                        store.toggleFunction(.noiseReduction)
                    }
                    LevelSlider(title: "", value: store.levelBinding(.nrLevel), width: 170)
                }
                HStack(spacing: 6) {
                    FunctionChip(title: "NB", isOn: rig.isOn(.noiseBlanker), help: "Noise blanker") {
                        store.toggleFunction(.noiseBlanker)
                    }
                    LevelSlider(title: "", value: store.levelBinding(.nbLevel), width: 170)
                }
            }
        }
        .padding()
        .frame(width: 360)
        .disabled(!store.rig.isConnected)
    }
}

/// A slider for a 0...255 control whose centre (128) is "no change", showing the offset
/// from the centre (−128 ... +127). Double-tap the value to return to the centre.
struct CentredSlider: View {
    let title: String
    @Binding var value: Double
    var width: CGFloat = 200

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 40, alignment: .leading)
            Slider(value: $value, in: 0...255)
                .frame(width: width)
            Text(Self.offsetText(value))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
                .onTapGesture(count: 2) { value = Double(Level.centre) }
                .help("Double-tap to centre")
        }
    }

    /// 128 -> "0", 140 -> "+12", 100 -> "−28".
    static func offsetText(_ value: Double) -> String {
        let offset = Int(value.rounded()) - Level.centre
        return offset > 0 ? "+\(offset)" : offset < 0 ? "−\(-offset)" : "0"
    }
}
