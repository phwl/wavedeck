// GUI LAYER
// S-meter, AF gain, RF gain, squelch, filter selection and P.AMP / ATT / AGC / NB / NR.

import SwiftUI

struct ReceiverPanel: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        // One row when there is room (iPad landscape, Mac), otherwise two.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                meter
                sliders
                filterPicker
                functions
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 18) {
                    meter
                    filterPicker
                    functions
                    Spacer(minLength: 0)
                }
                HStack(spacing: 18) {
                    sliders
                    Spacer(minLength: 0)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 18) {
                    meter
                    filterPicker
                    Spacer(minLength: 0)
                }
                HStack(spacing: 18) {
                    functions
                    Spacer(minLength: 0)
                }
                HStack(spacing: 18) {
                    sliders
                    Spacer(minLength: 0)
                }
            }
        }
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 6)
        .disabled(!store.rig.isConnected)
    }

    private var meter: some View {
        SMeterView(meter: store.rig.sMeter, scale: store.profile.sMeterScale)
            .frame(width: 260)
    }

    private var functions: some View {
        ReceiverFunctionsRow(store: store)
    }

    private var sliders: some View {
        HStack(spacing: 18) {
            LevelSlider(title: "AF", value: levelBinding(.afGain))
            LevelSlider(title: "RF", value: levelBinding(.rfGain))
            LevelSlider(title: "SQL", value: levelBinding(.squelch))
        }
    }

    private var filterPicker: some View {
        Picker("Filter", selection: filterBinding) {
            ForEach(store.profile.filters, id: \.self) { filter in
                Text("FIL\(filter)").tag(Optional(filter))
            }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .disabled(store.rig.filter == nil)
        .fixedSize()
    }

    /// Shows the radio's level; moving the slider sets it (0...255).
    private func levelBinding(_ level: Level) -> Binding<Double> {
        Binding(
            get: { Double(store.rig.levels[level] ?? 0) },
            set: { newValue in
                let value = Int(newValue.rounded())
                if value != store.rig.levels[level] { store.setLevel(level, to: value) }
            })
    }

    // Pickers never get a nil selection (SwiftUI logs a warning on every redraw): until the
    // radio reports a value the first item is shown, the picker is disabled, and nothing is sent.
    private var filterBinding: Binding<Int?> {
        Binding(
            get: { store.rig.filter ?? store.profile.filters.first },
            set: { newValue in
                guard let filter = newValue, let current = store.rig.filter, filter != current else { return }
                store.setFilter(filter)
            })
    }
}

/// A short labelled slider for a 0...255 level, with the value as a percentage.
struct LevelSlider: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)
            Slider(value: $value, in: 0...255)
                .frame(width: 120)
            Text("\(Int((value / 255 * 100).rounded()))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .leading)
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
