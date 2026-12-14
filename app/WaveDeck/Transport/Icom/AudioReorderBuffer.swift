// TRANSPORT LAYER
//
// Puts received audio packets back in order of their RS-BA1 sequence numbers before they
// are played, recorded or decoded. Over Wi-Fi a packet is sometimes lost: the stream asks
// the radio to send it again, and the copy arrives a little later, after packets that
// followed it. Passing packets on as they arrive would then drop the lost samples and
// insert the late ones in the wrong place, which shifts the timing of the audio without
// any audible gap and corrupts packet-radio frames.
//
// Packets that arrive in order are released at once, so no delay is added normally. When
// one is missing, later packets are held, up to `depth` of them. If the missing packet
// arrives meanwhile it is put in its place; if not, it is counted as lost and replaced by
// silence of the usual packet length, so that the timing of what follows is kept. A copy
// arriving after its place has been filled with silence is counted as late and dropped. A
// copy of a packet already played is a harmless duplicate (the original was only delayed,
// but had already been requested again) and is dropped without being counted as late. Sequence
// numbers used by idle packets carry no audio and are skipped without counting a loss, as is
// number 0 when the numbering wraps round and 1 has already arrived.

import Foundation

struct AudioReorderBuffer {
    /// Packets held while waiting for a missing one. The radio sends 20 ms per packet, and a
    /// re-sent copy was seen to arrive after more than four packets (80 ms), so 12 (240 ms)
    /// leaves time for the request and the copy to cross the Wi-Fi.
    let depth: Int

    private(set) var lostPackets = 0
    private(set) var latePackets = 0
    private(set) var duplicatePackets = 0

    private var next: UInt16?
    private var held: [UInt16: [Float]] = [:]        // empty array: a skipped (idle) number
    private var packetSamples = 0
    private var filledWithSilence: [UInt16] = []     // recent numbers given up on, newest last

    init(depth: Int = 12) {
        self.depth = depth
    }

    /// An audio packet arrived. Returns the blocks now ready, in order.
    mutating func add(seq: UInt16, samples: [Float]) -> [[Float]] {
        if !samples.isEmpty { packetSamples = samples.count }
        return place(seq, samples)
    }

    /// An idle packet used up `seq` without audio. Returns the blocks now ready, in order.
    mutating func skip(seq: UInt16) -> [[Float]] {
        place(seq, [])
    }

    private mutating func place(_ seq: UInt16, _ samples: [Float]) -> [[Float]] {
        guard let expected = next else {
            next = seq &+ 1
            return samples.isEmpty ? [] : [samples]
        }
        let ahead = Int(Int16(bitPattern: seq &- expected))
        if abs(ahead) > 1_000 {                       // the radio restarted its numbering
            held.removeAll()
            next = seq &+ 1
            return samples.isEmpty ? [] : [samples]
        }
        if ahead < 0 {                                // its place was already played or filled
            if !samples.isEmpty {
                if filledWithSilence.contains(seq) { latePackets += 1 } else { duplicatePackets += 1 }
            }
            return []
        }
        held[seq] = samples
        var out: [[Float]] = []
        releaseInOrder(into: &out)
        while held.count > depth {                    // waited long enough: give the gap up
            lostPackets += 1
            if let n = next {
                filledWithSilence.append(n)
                if filledWithSilence.count > 64 { filledWithSilence.removeFirst() }
            }
            if packetSamples > 0 { out.append([Float](repeating: 0, count: packetSamples)) }
            next = next.map { $0 &+ 1 }
            releaseInOrder(into: &out)
        }
        return out
    }

    private mutating func releaseInOrder(into out: inout [[Float]]) {
        while let n = next {
            if let samples = held.removeValue(forKey: n) {
                if !samples.isEmpty { out.append(samples) }
                next = n &+ 1
            } else if n == 0 && held[1] != nil {
                next = 1                              // numbering may skip 0 when it wraps round
            } else {
                break
            }
        }
    }
}
