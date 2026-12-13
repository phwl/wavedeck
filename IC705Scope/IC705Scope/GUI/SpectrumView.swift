// GUI LAYER
// Spectrum trace: one sweep drawn as a line with a light fill.

import SwiftUI

struct SpectrumView: View {
    let values: [UInt8]
    let maxAmplitude: Int

    var lineColor: Color = .cyan
    var gridLines = 4

    var body: some View {
        Canvas { context, size in
            drawGrid(in: &context, size: size)
            drawTrace(in: &context, size: size)
        }
        .background(Color(white: 0.05))
        .overlay(CenterMarker())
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
        let step = size.width / CGFloat(values.count - 1)

        var trace = Path()
        for (i, v) in values.enumerated() {
            let point = CGPoint(x: CGFloat(i) * step,
                                y: size.height * (1 - min(CGFloat(v) / maxA, 1)))
            if i == 0 { trace.move(to: point) } else { trace.addLine(to: point) }
        }

        var fill = trace
        fill.addLine(to: CGPoint(x: size.width, y: size.height))
        fill.addLine(to: CGPoint(x: 0, y: size.height))
        fill.closeSubpath()

        context.fill(fill, with: .color(lineColor.opacity(0.15)))
        context.stroke(trace, with: .color(lineColor), lineWidth: 1)
    }
}

/// Thin vertical line in the middle of the scope.
struct CenterMarker: View {
    var body: some View {
        Rectangle()
            .fill(Color.red.opacity(0.5))
            .frame(width: 1)
            .allowsHitTesting(false)
    }
}
