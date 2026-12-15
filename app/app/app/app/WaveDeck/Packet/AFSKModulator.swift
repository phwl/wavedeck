// PACKET LAYER
//
// Bell 202 AFSK modulator: frame -> HDLC bits -> NRZI -> continuous-phase tones.
// Makes the audio of every packet transmitted (beacons, messages, acknowledgements), and the
// test signals of the unit tests.

import Foundation

enum AFSKModulator {

    /// The number of flags that last at least `milliseconds` (TXDELAY): time for the
    /// radio to key up and for receivers to open their squelch and lock on.
    static func flags(forMilliseconds milliseconds: Double) -> Int {
        max(1, Int((milliseconds / 1000 * AFSKDemodulator.baud / 8).rounded(.up)))
    }

    /// Audio for one frame (given without FCS), samples in -amplitude...amplitude.
    /// The leading flags give the receiver time to lock (and the radio time to key up).
    static func audio(for frame: [UInt8], sampleRate: Double,
                      leadingFlags: Int = 32, trailingFlags: Int = 3,
                      amplitude: Float = 0.5) -> [Float] {
        let bits = HDLCEncoder.bits(for: frame, leadingFlags: leadingFlags, trailingFlags: trailingFlags)
        let samplesPerBit = sampleRate / AFSKDemodulator.baud
        var samples: [Float] = []
        samples.reserveCapacity(Int(Double(bits.count) * samplesPerBit) + 1)
        var mark = true
        var phase = 0.0
        for (n, bit) in bits.enumerated() {
            if !bit { mark.toggle() }                   // NRZI: 0 = change of tone
            let step = 2 * Double.pi * (mark ? AFSKDemodulator.markHz : AFSKDemodulator.spaceHz) / sampleRate
            let count = Int((Double(n + 1) * samplesPerBit).rounded()) - Int((Double(n) * samplesPerBit).rounded())
            for _ in 0..<count {
                samples.append(amplitude * Float(sin(phase)))
                phase += step
                if phase > 2 * Double.pi { phase -= 2 * Double.pi }
            }
        }
        return samples
    }
}
