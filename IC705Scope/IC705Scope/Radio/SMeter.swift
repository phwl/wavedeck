// RADIO CONTROL LAYER
// Converts the radio's raw S-meter value (0...255) into S-units and dB over S9,
// using the calibration points in RigProfile (from wfview's rigs/IC-705.rig).

import Foundation

struct SMeter: Equatable, Sendable {
    /// (raw value, dB relative to S9) pairs, in rising order.
    typealias Calibration = [(raw: Int, dB: Double)]

    let raw: Int
    let dBOverS9: Double

    init(raw: Int, calibration: Calibration) {
        self.raw = raw
        self.dBOverS9 = SMeter.interpolate(raw: Double(raw), calibration: calibration)
    }

    /// "S7", "S9", "S9+20" (6 dB per S-unit below S9).
    var label: String {
        if dBOverS9 < 0 {
            return "S\(max(0, Int((9 + dBOverS9 / 6).rounded())))"
        }
        let over = Int((dBOverS9 / 10).rounded()) * 10
        return over == 0 ? "S9" : "S9+\(over)"
    }

    static func == (a: SMeter, b: SMeter) -> Bool { a.raw == b.raw }

    /// Raw value for a given dB over S9; used to place scale marks.
    static func raw(forDB dB: Double, calibration: Calibration) -> Double {
        guard let first = calibration.first, let last = calibration.last else { return 0 }
        if dB <= first.dB { return Double(first.raw) }
        if dB >= last.dB { return Double(last.raw) }
        for (a, b) in zip(calibration, calibration.dropFirst()) where dB <= b.dB {
            return Double(a.raw) + (dB - a.dB) / (b.dB - a.dB) * Double(b.raw - a.raw)
        }
        return Double(last.raw)
    }

    private static func interpolate(raw: Double, calibration: Calibration) -> Double {
        guard let first = calibration.first, let last = calibration.last else { return 0 }
        if raw <= Double(first.raw) { return first.dB }
        if raw >= Double(last.raw) { return last.dB }
        for (a, b) in zip(calibration, calibration.dropFirst()) where raw <= Double(b.raw) {
            return a.dB + (raw - Double(a.raw)) / Double(b.raw - a.raw) * (b.dB - a.dB)
        }
        return last.dB
    }
}
