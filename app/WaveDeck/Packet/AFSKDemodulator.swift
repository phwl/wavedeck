// PACKET LAYER
//
// Bell 202 AFSK demodulator for 1200-baud packet radio: mark 1200 Hz, space 2200 Hz.
//
// Each tone is measured by correlating the audio with a quadrature oscillator at that
// frequency over a sliding window of 1.125 ms. That is a little longer than one bit
// (0.83 ms): over 1 ms the two tones differ by exactly one cycle, so they separate cleanly,
// and the extra length averages out noise. At 8 kHz a one-bit window (7 samples) let
// low-frequency FM noise leak into the mark detector, and a strong packet recorded from
// the IC-705 failed to decode; with 9 samples it decodes, and with added noise far more
// often. FM pre-emphasis and de-emphasis leave
// the two tones at different levels ("twist"), so each tone's amplitude is divided by its
// own slowly decaying peak. In strong noise those peaks are mostly noise and some twist
// remains, so PacketReceiver compares the two levels in several slicers, each with a
// different gain on the space tone (the multiple-slicer method of Dire Wolf).
//
// BitClock then recovers the bit timing, and NRZI decoding gives the data bits: a change
// of tone is a 0, no change is a 1.
//
// Works at any audio rate from 8 kHz up. Pure computation: no audio or radio types.

import Foundation

struct AFSKDemodulator {

    static let baud = 1200.0
    /// Length of the tone correlators' window: 1.125 ms (9 samples at 8 kHz, 18 at 16 kHz).
    static let windowSeconds = 1.125e-3

    static func windowLength(sampleRate: Double) -> Int {
        max(2, Int((sampleRate * windowSeconds).rounded()))
    }
    let sampleRate: Double

    private var mark: ToneCorrelator
    private var space: ToneCorrelator
    private var markPeak: Float = 1e-6
    private var spacePeak: Float = 1e-6
    private let peakAttack: Float = 0.3
    private let peakDecay: Float

    init(sampleRate: Double, markHz: Double = 1200, spaceHz: Double = 2200) {
        self.sampleRate = sampleRate
        let window = Self.windowLength(sampleRate: sampleRate)
        mark = ToneCorrelator(hz: markHz, sampleRate: sampleRate, window: window)
        space = ToneCorrelator(hz: spaceHz, sampleRate: sampleRate, window: window)
        peakDecay = Float(exp(-1.0 / (0.5 * sampleRate)))                // falls to 37% in 0.5 s
    }

    /// One audio sample in, the two tones' normalised levels out (each about 0...1).
    mutating func tones(_ x: Float) -> (mark: Float, space: Float) {
        let m = mark.process(x)
        let s = space.process(x)
        markPeak = m > markPeak ? markPeak + peakAttack * (m - markPeak) : markPeak * peakDecay
        spacePeak = s > spacePeak ? spacePeak + peakAttack * (s - spacePeak) : spacePeak * peakDecay
        return (m / max(markPeak, 1e-6), s / max(spacePeak, 1e-6))
    }

    /// One audio sample in, one demodulated value out: above 0 for mark, below for space.
    mutating func process(_ x: Float) -> Float {
        let t = tones(x)
        return t.mark - t.space
    }
}

/// Amplitude of one tone over a sliding window, by quadrature correlation.
struct ToneCorrelator {
    private let step: Double                    // oscillator phase step, radians per sample
    private var phase = 0.0
    private var inPhase: [Double]
    private var quadrature: [Double]
    private var index = 0
    private var sumI = 0.0
    private var sumQ = 0.0

    init(hz: Double, sampleRate: Double, window: Int) {
        step = 2 * Double.pi * hz / sampleRate
        inPhase = Array(repeating: 0, count: window)
        quadrature = Array(repeating: 0, count: window)
    }

    mutating func process(_ x: Float) -> Float {
        let i = Double(x) * cos(phase)
        let q = Double(x) * sin(phase)
        phase += step
        if phase > 2 * Double.pi { phase -= 2 * Double.pi }
        sumI += i - inPhase[index]
        sumQ += q - quadrature[index]
        inPhase[index] = i
        quadrature[index] = q
        index = (index + 1) % inPhase.count
        return Float((sumI * sumI + sumQ * sumQ).squareRoot())
    }
}

/// Recovers the bit timing from the demodulated signal with a simple digital PLL.
/// Bits are sampled when the phase wraps; tone changes should fall half-way between,
/// so each change seen nudges the phase towards 0.5.
struct BitClock {
    private let step: Double                    // bits per sample
    private let gain = 0.3
    private var phase = 0.0
    private var level = false

    init(sampleRate: Double, baud: Double = AFSKDemodulator.baud) {
        step = baud / sampleRate
    }

    /// The tone (true = mark) when a bit is due, otherwise nil.
    mutating func process(_ demodulated: Float) -> Bool? {
        let now = demodulated > 0
        if now != level {
            phase -= gain * (phase - 0.5)
            level = now
        }
        phase += step
        guard phase >= 1 else { return nil }
        phase -= 1
        return level
    }
}
