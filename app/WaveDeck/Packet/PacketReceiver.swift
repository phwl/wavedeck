// PACKET LAYER — public interface for receiving
//
// Audio in, AX.25 frames out:
//   AFSKDemodulator -> BitClock -> NRZI -> HDLCDecoder (flags, unstuffing, FCS) -> AX25Frame
//
// Not thread-safe: feed it from one thread (the GUI feeds it on the main thread).

struct PacketReceiver {

    let sampleRate: Double

    private var demodulator: AFSKDemodulator
    private var clock: BitClock
    private var hdlc = HDLCDecoder()
    private var lastTone = true

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        demodulator = AFSKDemodulator(sampleRate: sampleRate)
        clock = BitClock(sampleRate: sampleRate)
    }

    /// Decodes a block of audio (mono, -1...1). Returns the frames completed in it.
    mutating func process(_ samples: [Float]) -> [AX25Frame] {
        var frames: [AX25Frame] = []
        for sample in samples {
            guard let tone = clock.process(demodulator.process(sample)) else { continue }
            let bit = tone == lastTone                  // NRZI: no change of tone = 1
            lastTone = tone
            if let bytes = hdlc.process(bit), let frame = AX25Frame(bytes: bytes) {
                frames.append(frame)
            }
        }
        return frames
    }
}
