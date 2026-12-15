// GUI LAYER
// S-meter, filter selection, the receiver functions, and AF gain, RF gain and squelch,
// on as many lines as the width needs (FlowRow).

import SwiftUI

struct ReceiverPanel: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        // As many lines as the width needs (FlowRow): one on a wide Mac window, more on an iPad.
        FlowRow(spacing: 18, lineSpacing: 4) {
            meter
            filterPicker
            functions
            LevelSlider(title: "AF", value: store.levelBinding(.afGain))
            LevelSlider(title: "RF", value: store.levelBinding(.rfGain))
            LevelSlider(title: "SQL", value: store.levelBinding(.squelch))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 4)
        .disabled(!store.rig.isConnected)
    }

    /// The S-meter, or while transmitting the power, SWR and ALC, as on the radio's display.
    private var meter: some View {
        Group {
            if store.rig.transmitting {
                TransmitMeters(meters: store.rig.transmitMeters)
            } else {
                SMeterView(meter: store.rig.sMeter, scale: store.profile.sMeterScale)
            }
        }
        .frame(minWidth: 260, minHeight: 24, alignment: .leading)
    }

    private var functions: some View {
        ReceiverFunctionsRow(store: store)
    }

    /// FIL1...FIL3, each drawn as its passband so the widest and narrowest are plain to see.
    private var filterPicker: some View {
        let profile = store.profile
        return FilterWidthPicker(
            filters: profile.filters,
            widthsHz: profile.filters.map {
                profile.filterWidthHz($0, mode: store.rig.mode, dataMode: store.rig.dataMode ?? false)
            },
            selection: store.rig.filter,
            onSelect: { filter in
                if filter != store.rig.filter { store.setFilter(filter) }
            })
        .disabled(store.rig.filter == nil)
    }
}

/// A short labelled slider with the value as a percentage. By default for a 0...255 level.
struct LevelSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...255
    /// The value shown as 100%.
    var full: Double = 255
    var width: CGFloat = 120

    var body: some View {
        HStack(spacing: 6) {
            if !title.isEmpty {
                // Sized to the text, so the larger type of the iPad never breaks "SQL" or "PWR".
                Text(title)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 30, alignment: .trailing)
            }
            Slider(value: $value, in: range)
                .frame(width: width)
            Text("\(Int((value / full * 100).rounded()))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 48, alignment: .leading)
        }
    }
}

/// Horizontal S-meter: bar up to the current reading, with S1...S9 and +20/+40/+60 marks.
struct SMeterView: View {
    let meter: SMeter?
    let scale: MeterScale
    private var maxRaw: Int { scale.maxRaw }

    private struct Mark: Identifiable {
        let label: String
        let dB: Double
        var id: String { label }
    }

    private static let marks: [Mark] = [
        Mark(label: "1", dB: -48), Mark(label: "3", dB: -36), Mark(label: "5", dB: -24),
        Mark(label: "7", dB: -12), Mark(label: "9", dB: 0), Mark(label: "+20", dB: 20),
        Mark(label: "+40", dB: 40), Mark(label: "+60", dB: 60)
    ]

    var body: some View {
        HStack(spacing: 8) {
            Text(meter?.label ?? "S–")
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .monospacedDigit()
                .frame(width: 64, alignment: .leading)

            GeometryReader { geometry in
                let width = geometry.size.width
                let s9 = position(forDB: 0, width: width)
                ZStack(alignment: .topLeading) {
                    // Track
                    RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.08))
                        .frame(height: 10)
                    // Reading: green up to S9, red above
                    if let meter {
                        let x = min(width, CGFloat(meter.raw) / CGFloat(max(1, maxRaw)) * width)
                        Rectangle().fill(Color.green)
                            .frame(width: min(x, s9), height: 10)
                        if x > s9 {
                            Rectangle().fill(Color.red)
                                .frame(width: x - s9, height: 10)
                                .offset(x: s9)
                        }
                    }
                    // Scale marks
                    ForEach(Self.marks) { mark in
                        Text(mark.label)
                            .font(.system(size: 9))
                            .foregroundStyle(mark.dB > 0 ? Color.red : Color.secondary)
                            .fixedSize()
                            .position(x: position(forDB: mark.dB, width: width), y: 18)
                    }
                }
            }
            .frame(height: 24)
        }
    }

    private func position(forDB dB: Double, width: CGFloat) -> CGFloat {
        CGFloat(scale.raw(forValue: dB)) / CGFloat(max(1, maxRaw)) * width
    }
}
