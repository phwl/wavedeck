// RADIO CONTROL LAYER
// Meter calibration: turns the radio's raw 0...255 meter values into real units
// by interpolating between calibration points from wfview's rigs/IC-705.rig.

import Foundation

/// Calibration points (raw value, real value) in rising order, with interpolation both ways.
struct MeterScale: Sendable {
    let points: [(raw: Int, value: Double)]

    /// Real value for a raw reading.
    func value(forRaw raw: Int) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        if raw <= first.raw { return first.value }
        if raw >= last.raw { return last.value }
        for (a, b) in zip(points, points.dropFirst()) where raw <= b.raw {
            return a.value + Double(raw - a.raw) / Double(b.raw - a.raw) * (b.value - a.value)
        }
        return last.value
    }

    /// Raw reading for a real value (used to place scale marks).
    func raw(forValue value: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        if value <= first.value { return Double(first.raw) }
        if value >= last.value { return Double(last.raw) }
        for (a, b) in zip(points, points.dropFirst()) where value <= b.value {
            return Double(a.raw) + (value - a.value) / (b.value - a.value) * Double(b.raw - a.raw)
        }
        return Double(last.raw)
    }

    var maxRaw: Int { points.last?.raw ?? 255 }
}

/// S-meter reading in S-units and dB over S9.
struct SMeter: Equatable, Sendable {
    let raw: Int
    let dBOverS9: Double

    init(raw: Int, scale: MeterScale) {
        self.raw = raw
        self.dBOverS9 = scale.value(forRaw: raw)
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
}
