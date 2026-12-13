// TRANSPORT LAYER
//
// Sends transmit audio at a steady pace. Microphone audio arrives in irregular blocks
// (often 100 ms at a time, and via the main thread), but the radio plays it from a buffer
// of about 150 ms, so packets sent in bursts would leave gaps. Instead a small reserve is
// gathered and then one packet goes out every 20 ms.
//
// Plain value type: the link calls it on its own queue, and the clock is passed in so
// that it can be tested.

struct TransmitPacer {

    let packetBytes: Int
    let interval = 0.02             // seconds per packet
    let reservePackets = 4          // gathered before sending starts (80 ms)
    let maxBacklogPackets = 12      // older audio beyond this is dropped (240 ms)
    let maxCatchUp = 3              // packets due at once before the clock is restarted
    let idleAfter = 0.5             // seconds without new audio: the over has ended

    private(set) var pending: [UInt8] = []
    private var pacing = false      // reserve reached, packets going out
    private var start = 0.0
    private var sent = 0
    private var lastAdded = 0.0
    private var holdingClip = false             // a prepared clip is queued: drop nothing

    init(packetBytes: Int) {
        self.packetBytes = packetBytes
    }

    /// New audio, already encoded, at time `now` (seconds, any fixed origin). Live audio may
    /// be trimmed to keep the delay short; a clip (live = false) is always sent whole.
    mutating func add(_ bytes: [UInt8], now: Double, live: Bool = true) {
        pending += bytes
        lastAdded = now
        if !live { holdingClip = true }
    }

    /// Call every `interval`. Returns the packets due at `now`: none until the reserve is
    /// reached, then one per interval. Elapsed time sets the count, so timer jitter does not
    /// change the rate.
    mutating func tick(now: Double) -> [[UInt8]] {
        let queued = pending.count / packetBytes
        if !pacing {
            guard queued >= reservePackets else { return [] }
            pacing = true
            start = now
            sent = 0
        }
        if queued > maxBacklogPackets && !holdingClip { // keep the delay of live audio bounded
            pending.removeFirst((queued - reservePackets) * packetBytes)
        }
        var due = Int((now - start) / interval) + 1 - sent
        if due > maxCatchUp {                           // the timer was held up: no burst
            start = now
            sent = 0
            due = 1
        }
        var packets: [[UInt8]] = []
        while due > 0 {
            guard pending.count >= packetBytes else {
                pacing = false                          // ran dry: gather the reserve again
                holdingClip = false
                break
            }
            packets.append(Array(pending.prefix(packetBytes)))
            pending.removeFirst(packetBytes)
            sent += 1
            due -= 1
        }
        return packets
    }

    /// No audio has arrived for a while, and nothing is still being paced out (a clip
    /// finishes first), so the timer can stop and any remnant be dropped.
    func isIdle(now: Double) -> Bool {
        now - lastAdded > idleAfter && (!pacing || pending.count < packetBytes)
    }

    /// Drops anything left over (less than one packet at the end of an over).
    mutating func reset() {
        pending.removeAll()
        pacing = false
        holdingClip = false
    }
}
