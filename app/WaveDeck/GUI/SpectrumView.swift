// GUI LAYER
// Spectrum trace: one sweep drawn as a line with a light fill. The vertical axis runs from the
// waterfall's Floor (a fraction of full scale, shared so one control sets both) at the bottom
// to the radio's full scale at the top; the radio's values are already logarithmic.

import SwiftUI

struct SpectrumView: View {
    let values: [UInt8]
    let maxAmplitude: Int
    var floor: Double = 0

    var lineColor: Color = .cyan
    var gridLines = 4

    var body: some View {
        Canvas { context, size in
            drawGrid(in: &context, size: size)
            drawTrace(in: &context, size: size)
        }
        .background(Color(white: 0.05))
    }

    private func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        var grid = Path()
        for i in 1..<gridLines {
            let y = size.height * CGFloat(i) / CGFloat(gridLines)
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(grid, with: .color(.white.opacity(0.1)), lineWidth: 0.5)
    }

    private func drawTrace(in context: inout GraphicsContext, size: CGSize) {
        guard values.count > 1 else { return }
        let maxA = CGFloat(max(1, maxAmplitude))
        let low = CGFloat(min(max(floor, 0), 0.95))
        let step = size.width / CGFloat(values.count - 1)

        var trace = Path()
        for (i, v) in values.enumerated() {
            let point = CGPoint(x: CGFloat(i) * step,
                                y: size.height * (1 - Self.height(CGFloat(v) / maxA, floor: low)))
            if i == 0 { trace.move(to: point) } else { trace.addLine(to: point) }
        }

        var fill = trace
        fill.addLine(to: CGPoint(x: size.width, y: size.height))
        fill.addLine(to: CGPoint(x: 0, y: size.height))
        fill.closeSubpath()

        context.fill(fill, with: .color(lineColor.opacity(0.15)))
        context.stroke(trace, with: .color(lineColor), lineWidth: 1)
    }

    /// Fraction of the height for a level (fraction of full scale): 0 at the floor, 1 at full scale.
    static func height(_ level: CGFloat, floor: CGFloat) -> CGFloat {
        min(max((level - floor) / (1 - floor), 0), 1)
    }
}
