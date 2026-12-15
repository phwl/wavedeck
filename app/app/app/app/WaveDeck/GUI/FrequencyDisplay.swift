// GUI LAYER
//
// Icom-style frequency readout, e.g. "14.074 000".
//   - Tap a digit to make it the tuning step; a small ▼ marks the chosen digit.
//   - Drag up/down on the readout to tune, one step per dragStep points.
// The parent does the actual tuning through onTune(steps).

import SwiftUI

struct FrequencyDisplay: View {
    let hz: Int?
    @Binding var stepHz: Int
    let onTune: (Int) -> Void          // number of steps, negative = down

    var fontSize: CGFloat = 34
    /// Digit colour; red while transmitting.
    var color: Color = .primary
    private let dragStep: CGFloat = 14   // points of drag per tuning step

    @State private var dragStepsApplied = 0

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(Self.characters(for: hz).enumerated()), id: \.offset) { _, item in
                if let place = item.placeHz {
                    digit(item.text, place: place)
                } else {
                    Text(item.text)
                        .font(font)
                        .foregroundStyle(color)
                        .padding(.horizontal, item.text == " " ? 2 : 0)
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
        .contentShape(Rectangle())
        .gesture(dragToTune)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(hz.map { "\(Double($0) / 1_000_000) megahertz" } ?? "No frequency"))
        .accessibilityAdjustableAction { direction in
            onTune(direction == .increment ? 1 : -1)
        }
    }

    private var font: Font {
        .system(size: fontSize, weight: .semibold, design: .monospaced)
    }

    /// One tappable digit with its step marker above it.
    private func digit(_ text: String, place: Int) -> some View {
        VStack(spacing: 0) {
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: fontSize * 0.28))
                .foregroundStyle(Color.accentColor)
                .opacity(place == stepHz ? 1 : 0)
            Text(text)
                .font(font)
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .contentShape(Rectangle())
        .onTapGesture { stepHz = place }
    }

    /// Vertical drag: up = higher frequency, one step every dragStep points.
    private var dragToTune: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                let steps = Int(-value.translation.height / dragStep)
                if steps != dragStepsApplied {
                    onTune(steps - dragStepsApplied)
                    dragStepsApplied = steps
                }
            }
            .onEnded { _ in dragStepsApplied = 0 }
    }

    // MARK: Layout of the characters

    struct Glyph {
        let text: String
        let placeHz: Int?              // value of this digit's place, nil for "." and " "
    }

    /// 14074000 -> 1 4 . 0 7 4 _ 0 0 0, each digit tagged with its place value.
    static func characters(for hz: Int?) -> [Glyph] {
        guard let hz, hz > 0 else {
            return "—.——— ———".map { Glyph(text: String($0), placeHz: nil) }
        }
        let mhz = String(hz / 1_000_000)
        let khz = String(format: "%03d", (hz / 1_000) % 1_000)
        let units = String(format: "%03d", hz % 1_000)

        var out: [Glyph] = []
        for (i, c) in mhz.enumerated() {
            out.append(Glyph(text: String(c), placeHz: pow10(6 + mhz.count - 1 - i)))
        }
        out.append(Glyph(text: ".", placeHz: nil))
        for (i, c) in khz.enumerated() {
            out.append(Glyph(text: String(c), placeHz: pow10(5 - i)))
        }
        out.append(Glyph(text: " ", placeHz: nil))
        for (i, c) in units.enumerated() {
            out.append(Glyph(text: String(c), placeHz: pow10(2 - i)))
        }
        return out
    }

    /// Place value of the leftmost digit for `hz` (e.g. 10 MHz for 14.074 000),
    /// the coarsest step the marker can move to.
    static func highestPlace(for hz: Int?) -> Int {
        guard let hz, hz > 0 else { return 100_000_000 }
        return pow10(6 + String(hz / 1_000_000).count - 1)
    }

    private static func pow10(_ n: Int) -> Int {
        (0..<max(0, n)).reduce(1) { value, _ in value * 10 }
    }
}
