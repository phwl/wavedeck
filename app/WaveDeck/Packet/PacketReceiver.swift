// PACKET LAYER — public interface for receiving
//
// Audio in, AX.25 frames out. Two paths run side by side on the same audio, one on the
// audio as received and one after a 900-2500 Hz band-pass filter. The filtered one copes
// better with the low-frequency noise of FM reception (weak packets recorded from the
// IC-705 decode only with it); the unfiltered one does slightly better in some other
// conditions.
//
// Each path measures the two tones once (AFSKDemodulator) and feeds them to several
// slicers. A slicer compares mark with space times a fixed gain, from -3 to +9 dB in
// 1.5 dB steps, and has its own BitClock, NRZI and HDLCDecoder (flags, unstuffing, FCS).
// FM de-emphasis and noise leave the space tone weaker than the mark by an amount that
// differs from station to station, and one of the gains usually suits it. This is the
// multiple-slicer method that Dire Wolf uses [WB2OSZ, "A Better APRS Packet Demodulator"].
// A weak telemetry packet recorded from the IC-705, with the space tone 5 dB down, decodes
// only at +1.5 to +4.5 dB. A frame decoded by more than one slicer is reported once,
// and a frame sent twice is reported twice.
//
// When a frame that followed a preamble fails its FCS, the slicer tries to repair it by
// inverting one or two of its least reliable tone decisions (FrameRepair, in HDLC.swift).
//
// Busy detection (DCD) uses only the 0 dB slicers, so extra slicers do not make the
// channel look busy more often.
//
// Not thread-safe: feed it from one thread (the GUI feeds it on the main thread).
//
// A C copy for benchmarks on long recordings is aprs-tests/c/packet-bench.c; change it to
// match when this receiver changes.

import Foundation

struct PacketReceiver {

    /// Space-tone gains of the slicers, in dB.
    static let slicerGainsDB: [Double] = [-3, -1.5, 0, 1.5, 3, 4.5, 6, 7.5, 9]

    let sampleRate: Double

    private var paths: [Path]
    private var recent: [(bytes: [UInt8], sample: Int)] = []
    private var sampleCount = 0

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        paths = [Path(sampleRate: sampleRate, filtered: false),
                 Path(sampleRate: sampleRate, filtered: true)]
    }

    /// A packet is being heard (data carrier detect), so the channel is busy.
    var channelBusy: Bool { paths.contains { $0.isBusy } }

    /// Decodes a block of audio (mono, -1...1). Returns the frames completed in it.
    mutating func process(_ samples: [Float]) -> [AX25Frame] {
        var frames: [AX25Frame] = []
        for sample in samples {
            sampleCount += 1
            for i in paths.indices {
                for bytes in paths[i].process(sample) where isNew(bytes) {
                    if let frame = AX25Frame(bytes: bytes) { frames.append(frame) }
                }
            }
        }
        return frames
    }

    /// False for a frame already reported by another slicer: the same bytes ending within half
    /// the frame's own duration. Slicers that decode one transmission finish within a few bits of
    /// each other, while a frame sent again (stations often send a frame twice back to back) ends
    /// at least one frame later and is reported again, as Dire Wolf does. A 2 s window merged those
    /// copies and cost about 20 frames per WA8LMF track. Suppressing repeats is the APRS layer's job.
    private mutating func isNew(_ bytes: [UInt8]) -> Bool {
        let window = Int(sampleRate * 2)
        let same = Int(0.5 * Double(bytes.count + 2) * 8 / AFSKDemodulator.baud * sampleRate)
        recent.removeAll { sampleCount - $0.sample > window }
        if recent.contains(where: { $0.bytes == bytes && sampleCount - $0.sample <= same }) { return false }
        recent.append((bytes: bytes, sample: sampleCount))
        return true
    }

    /// Optional band-pass and one demodulator, shared by the slicers.
    private struct Path {
        var filter: BandPassFilter?
        var demodulator: AFSKDemodulator
        var slicers: [Slicer]
        let busySlicer: Int

        init(sampleRate: Double, filtered: Bool) {
            filter = filtered ? BandPassFilter(sampleRate: sampleRate) : nil
            demodulator = AFSKDemodulator(sampleRate: sampleRate)
            slicers = PacketReceiver.slicerGainsDB.map { Slicer(sampleRate: sampleRate, gainDB: $0) }
            busySlicer = PacketReceiver.slicerGainsDB.firstIndex(of: 0) ?? 0
        }

        var isBusy: Bool { slicers[busySlicer].hdlc.isBusy }

        /// The bytes of each frame that passed its FCS check and ends at this sample.
        mutating func process(_ sample: Float) -> [[UInt8]] {
            let input = filter != nil ? filter!.process(sample) : sample
            let tones = demodulator.tones(input)
            var frames: [[UInt8]] = []
            for i in slicers.indices {
                if let bytes = slicers[i].process(tones) { frames.append(bytes) }
            }
            return frames
        }
    }

    /// One comparison of the tones, with its own bit clock, NRZI and HDLC decoder.
    private struct Slicer {
        /// Tone decisions kept for repair between two flags (a longest frame is about 3,300).
        static let maximumHistory = 4000

        let spaceGain: Float
        var clock: BitClock
        var hdlc = HDLCDecoder()
        var lastTone = true
        // Tone decisions since the last flag, with their margins |mark − g × space|, for repair
        var recentTones: [Bool] = []
        var recentMargins: [Float] = []
        var toneBeforeFrame = true
        var historyOverflowed = false

        init(sampleRate: Double, gainDB: Double) {
            spaceGain = Float(pow(10, gainDB / 20))
            clock = BitClock(sampleRate: sampleRate)
            recentTones.reserveCapacity(Self.maximumHistory)
            recentMargins.reserveCapacity(Self.maximumHistory)
        }

        mutating func process(_ tones: (mark: Float, space: Float)) -> [UInt8]? {
            let decision = tones.mark - spaceGain * tones.space
            guard let tone = clock.process(decision) else { return nil }
            let bit = tone == lastTone                      // NRZI: no change of tone = 1
            lastTone = tone
            if recentTones.count < Self.maximumHistory {
                recentTones.append(tone)
                recentMargins.append(abs(decision))
            } else {
                historyOverflowed = true
            }
            var frame = hdlc.process(bit)
            if hdlc.flagReceived {
                if frame == nil, hdlc.closedFrameFollowedPreamble, !historyOverflowed {
                    frame = FrameRepair.repair(tones: recentTones, margins: recentMargins, previous: toneBeforeFrame)
                }
                recentTones.removeAll(keepingCapacity: true)
                recentMargins.removeAll(keepingCapacity: true)
                toneBeforeFrame = tone
                historyOverflowed = false
            }
            return frame
        }
    }
}
