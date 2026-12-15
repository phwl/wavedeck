// PACKET LAYER
//
// FIR band-pass filter, 900 to 2500 Hz, used in front of one of the two demodulators in
// PacketReceiver. The noise of an FM receiver with no signal, or a weak one, is strongest
// below 1 kHz; removing it lets weak packets through that the unfiltered demodulator
// misses (two packets from a distant digipeater, recorded from the IC-705, decode only
// with it). About 8 ms long: 65 taps at 8 kHz. Hamming window.
//
// Pure computation: no audio or radio types.

import Foundation

struct BandPassFilter {

    private let taps: [Float]
    private var history: [Float]
    private var index = 0

    init(sampleRate: Double, low: Double = 900, high: Double = 2500, seconds: Double = 0.008) {
        let count = Int((sampleRate * seconds).rounded()) | 1            // odd, so symmetric
        let middle = Double(count - 1) / 2
        taps = (0..<count).map { i in
            let n = Double(i) - middle
            let ideal = 2 * high / sampleRate * Self.sinc(2 * high * n / sampleRate)
                      - 2 * low / sampleRate * Self.sinc(2 * low * n / sampleRate)
            let window = 0.54 - 0.46 * cos(2 * Double.pi * Double(i) / Double(count - 1))
            return Float(ideal * window)
        }
        history = Array(repeating: 0, count: count)
    }

    mutating func process(_ x: Float) -> Float {
        history[index] = x
        var sum: Float = 0
        var j = index
        for tap in taps {
            sum += tap * history[j]
            j = j == 0 ? history.count - 1 : j - 1
        }
        index = (index + 1) % history.count
        return sum
    }

    private static func sinc(_ x: Double) -> Double {
        x == 0 ? 1 : sin(Double.pi * x) / (Double.pi * x)
    }
}
