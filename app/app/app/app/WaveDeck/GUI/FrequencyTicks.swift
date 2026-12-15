// GUI LAYER
// Chooses "round" frequencies for the scope's x-axis: steps of 1, 2 or 5 × 10ⁿ Hz,
// about one label per minSpacing points, labelled in MHz with as many decimals as needed.

import CoreGraphics
import Foundation

enum FrequencyTicks {

    struct Tick: Identifiable {
        let hz: Int
        let label: String
        var id: Int { hz }
    }

    static let minSpacing: CGFloat = 80   // points between labels

    static func ticks(lowerHz: Int, upperHz: Int, width: CGFloat) -> [Tick] {
        guard upperHz > lowerHz, width > 0 else { return [] }
        let maxCount = max(2, Int(width / minSpacing))
        let stepHz = niceStep(span: upperHz - lowerHz, maxCount: maxCount)
        let decimals = min(6, max(3, 6 - Int(floor(log10(Double(stepHz))))))

        var ticks: [Tick] = []
        var hz = (lowerHz + stepHz - 1) / stepHz * stepHz        // first multiple of the step
        while hz <= upperHz {
            ticks.append(Tick(hz: hz, label: String(format: "%.\(decimals)f", Double(hz) / 1_000_000)))
            hz += stepHz
        }
        return ticks
    }

    /// Horizontal position of `hz` across `width`.
    static func x(for hz: Int, lowerHz: Int, upperHz: Int, width: CGFloat) -> CGFloat {
        guard upperHz > lowerHz else { return 0 }
        return CGFloat(Double(hz - lowerHz) / Double(upperHz - lowerHz)) * width
    }

    /// Smallest step of 1, 2 or 5 × 10ⁿ Hz that gives at most maxCount intervals.
    static func niceStep(span: Int, maxCount: Int) -> Int {
        let raw = Double(span) / Double(maxCount)
        let magnitude = pow(10, floor(log10(raw)))
        for multiplier in [1.0, 2.0, 5.0, 10.0] where multiplier * magnitude >= raw {
            return max(1, Int(multiplier * magnitude))
        }
        return max(1, Int(10 * magnitude))
    }
}
