// GUI LAYER
// Frequency axis under the waterfall: tick marks and MHz labels at round frequencies.

import SwiftUI

struct FrequencyScale: View {
    let lowerHz: Int
    let upperHz: Int
    let outOfRange: Bool

    private let labelHalfWidth: CGFloat = 30    // keeps edge labels on screen

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .topLeading) {
                ForEach(FrequencyTicks.ticks(lowerHz: lowerHz, upperHz: upperHz, width: width)) { tick in
                    let x = FrequencyTicks.x(for: tick.hz, lowerHz: lowerHz, upperHz: upperHz, width: width)
                    Rectangle()
                        .fill(Color.secondary)
                        .frame(width: 1, height: 4)
                        .position(x: x, y: 2)
                    Text(tick.label)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .position(x: min(max(x, labelHalfWidth), width - labelHalfWidth), y: 14)
                }
                if outOfRange {
                    Text("OUT OF RANGE")
                        .font(.system(.footnote, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 6)
                        .background(.bar)
                        .position(x: width / 2, y: 14)
                }
                if upperHz <= lowerHz {
                    Text("—")
                        .foregroundStyle(.secondary)
                        .position(x: width / 2, y: 14)
                }
            }
        }
        .frame(height: 24)
        .background(.bar)
    }
}

/// Faint vertical lines at the axis ticks, drawn over the spectrum trace.
struct FrequencyGrid: View {
    let lowerHz: Int
    let upperHz: Int

    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for tick in FrequencyTicks.ticks(lowerHz: lowerHz, upperHz: upperHz, width: size.width) {
                let x = FrequencyTicks.x(for: tick.hz, lowerHz: lowerHz, upperHz: upperHz, width: size.width)
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            context.stroke(lines, with: .color(.white.opacity(0.1)), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}
