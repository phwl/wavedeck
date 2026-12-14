// TRANSPORT LAYER
// Small helpers for reading and writing fixed-layout binary packets.

import Foundation

extension Array where Element == UInt8 {

    // MARK: Writing

    mutating func putLE16(_ v: UInt16, at o: Int) {
        self[o] = UInt8(truncatingIfNeeded: v)
        self[o + 1] = UInt8(truncatingIfNeeded: v >> 8)
    }

    mutating func putLE32(_ v: UInt32, at o: Int) {
        self[o] = UInt8(truncatingIfNeeded: v)
        self[o + 1] = UInt8(truncatingIfNeeded: v >> 8)
        self[o + 2] = UInt8(truncatingIfNeeded: v >> 16)
        self[o + 3] = UInt8(truncatingIfNeeded: v >> 24)
    }

    mutating func putBE16(_ v: UInt16, at o: Int) {
        self[o] = UInt8(truncatingIfNeeded: v >> 8)
        self[o + 1] = UInt8(truncatingIfNeeded: v)
    }

    mutating func putBE32(_ v: UInt32, at o: Int) {
        self[o] = UInt8(truncatingIfNeeded: v >> 24)
        self[o + 1] = UInt8(truncatingIfNeeded: v >> 16)
        self[o + 2] = UInt8(truncatingIfNeeded: v >> 8)
        self[o + 3] = UInt8(truncatingIfNeeded: v)
    }

    /// Copies up to `max` bytes of `src` into the array starting at `o`.
    mutating func putBytes(_ src: [UInt8], at o: Int, max: Int) {
        let n = Swift.min(src.count, max, count - o)
        guard n > 0 else { return }
        for i in 0..<n { self[o + i] = src[i] }
    }

    // MARK: Reading

    func le16(_ o: Int) -> UInt16 {
        UInt16(self[o]) | (UInt16(self[o + 1]) << 8)
    }

    func le32(_ o: Int) -> UInt32 {
        let b0 = UInt32(self[o])
        let b1 = UInt32(self[o + 1]) << 8
        let b2 = UInt32(self[o + 2]) << 16
        let b3 = UInt32(self[o + 3]) << 24
        return b0 | b1 | b2 | b3
    }

    func be16(_ o: Int) -> UInt16 {
        (UInt16(self[o]) << 8) | UInt16(self[o + 1])
    }

    /// Reads a zero-terminated ASCII string from a fixed-size field.
    func cString(_ o: Int, length: Int) -> String {
        guard o < count else { return "" }
        var bytes: [UInt8] = []
        for i in o..<Swift.min(count, o + length) {
            if self[i] == 0 { break }
            bytes.append(self[i])
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    func slice(_ o: Int, _ length: Int) -> [UInt8] {
        Array(self[o..<(o + length)])
    }
}

/// Creates and starts a repeating GCD timer on `queue`.
func makeRepeatingTimer(queue: DispatchQueue,
                        every interval: Double,
                        startingAfter delay: Double = 0,
                        _ handler: @escaping @Sendable () -> Void) -> DispatchSourceTimer {
    let t = DispatchSource.makeTimerSource(queue: queue)
    t.schedule(deadline: .now() + delay, repeating: interval)
    t.setEventHandler(handler: handler)
    t.resume()
    return t
}
