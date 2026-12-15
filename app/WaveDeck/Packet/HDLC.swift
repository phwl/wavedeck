// PACKET LAYER
//
// HDLC framing as used by AX.25 (ISO 3309, AX.25 2.2 section 3):
//   - each frame starts and ends with the flag 01111110 (7E);
//   - within a frame, a 0 is inserted after any five 1s in a row (bit stuffing), so the
//     flag cannot appear inside it; seven 1s in a row abort the frame;
//   - bytes are sent least significant bit first;
//   - the frame ends with a 16-bit frame check sequence (FCS), low byte first.

/// The FCS: CRC-16 with the reflected polynomial 8408 (x^16 + x^12 + x^5 + 1),
/// starting value FFFF and the result inverted (CRC-16/X-25).
enum FrameCheck {
    static func fcs(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                crc = crc & 1 != 0 ? (crc >> 1) ^ 0x8408 : crc >> 1
            }
        }
        return ~crc
    }

    /// The frame with its FCS appended, low byte first.
    static func appending(to bytes: [UInt8]) -> [UInt8] {
        let check = fcs(bytes)
        return bytes + [UInt8(check & 0xFF), UInt8(check >> 8)]
    }

    /// The frame without its FCS if the FCS is correct, otherwise nil.
    static func verified(_ bytes: [UInt8]) -> [UInt8]? {
        guard bytes.count > 2 else { return nil }
        let body = Array(bytes.dropLast(2))
        let received = UInt16(bytes[bytes.count - 2]) | UInt16(bytes[bytes.count - 1]) << 8
        return fcs(body) == received ? body : nil
    }
}

/// Data bits in, checked frames (without FCS) out. Also says whether the channel is busy
/// (data carrier detect): flags arriving closely together mean a packet is starting, and
/// the channel stays busy until that frame ends or is aborted. Random noise rarely gives
/// three flags within 120 bits.
struct HDLCDecoder {
    /// Shortest frame kept: two addresses (14), control, PID and FCS (2).
    static let minimumBytes = 18
    /// Longest: AX.25 allows 256 bytes of information plus up to 10 addresses.
    static let maximumBytes = 400

    private var ones = 0
    private var inFrame = false
    private var bits: [Bool] = []

    // Data carrier detect
    private let flagWindowBits = 120
    private let flagsForBusy = 3
    private var bitCount = 0
    private var recentFlags: [Int] = []                 // bit numbers of recent flags
    private var busyLatched = false

    // For FrameRepair
    private var openedAfterPreamble = false

    /// The last bit completed a flag (which closed the frame before it, if there was one).
    private(set) var flagReceived = false
    /// The frame closed by that flag had begun after a preamble: three flags within 120 bits.
    /// Only such frames are worth repairing; noise rarely produces a preamble.
    private(set) var closedFrameFollowedPreamble = false

    /// A packet is being received (or its opening flags are being heard).
    var isBusy: Bool {
        recentFlags.count >= flagsForBusy || (busyLatched && inFrame)
    }

    mutating func process(_ bit: Bool) -> [UInt8]? {
        bitCount += 1
        flagReceived = false
        if let oldest = recentFlags.first, bitCount - oldest > flagWindowBits {
            recentFlags.removeFirst()
        }
        if bit {
            ones += 1
            if ones >= 7 {                              // abort, or a channel of noise
                inFrame = false
                busyLatched = false
                bits.removeAll(keepingCapacity: true)
                return nil
            }
            append(true)
            return nil
        }
        defer { ones = 0 }
        switch ones {
        case 6:                                         // flag: 0 111111 0
            recentFlags.append(bitCount)
            if recentFlags.count >= flagsForBusy { busyLatched = true }
            flagReceived = true
            closedFrameFollowedPreamble = openedAfterPreamble
            openedAfterPreamble = recentFlags.count >= flagsForBusy
            let frame = finishFrame()
            inFrame = true                              // a flag also opens the next frame
            bits.removeAll(keepingCapacity: true)
            return frame
        case 5:                                         // stuffed 0: drop it
            return nil
        default:
            append(false)
            return nil
        }
    }

    private mutating func append(_ bit: Bool) {
        guard inFrame else { return }
        bits.append(bit)
        if bits.count > Self.maximumBytes * 8 {
            inFrame = false
            bits.removeAll(keepingCapacity: true)
        }
    }

    /// The frame just closed by a flag, if it is whole and its FCS is correct.
    private mutating func finishFrame() -> [UInt8]? {
        guard inFrame, bits.count >= 7 else { return nil }
        bits.removeLast(7)                              // the flag's leading 0 and six 1s
        guard bits.count % 8 == 0, bits.count / 8 >= Self.minimumBytes else { return nil }
        var bytes = [UInt8](repeating: 0, count: bits.count / 8)
        for (i, bit) in bits.enumerated() where bit {
            bytes[i / 8] |= 1 << (i % 8)                // least significant bit first
        }
        return FrameCheck.verified(bytes)
    }
}

enum HDLCEncoder {
    /// The bits to send for one frame (given without FCS): opening flags, the stuffed
    /// frame and FCS, and closing flags.
    static func bits(for frame: [UInt8], leadingFlags: Int, trailingFlags: Int) -> [Bool] {
        let flag: [Bool] = (0..<8).map { 0x7E & (1 << $0) != 0 }
        var out: [Bool] = []
        for _ in 0..<leadingFlags { out += flag }
        var ones = 0
        for byte in FrameCheck.appending(to: frame) {
            for i in 0..<8 {
                let bit = byte & (1 << i) != 0
                out.append(bit)
                ones = bit ? ones + 1 : 0
                if ones == 5 {
                    out.append(false)
                    ones = 0
                }
            }
        }
        for _ in 0..<trailingFlags { out += flag }
        return out
    }
}

/// Repair of a frame that failed its FCS. A wrong tone decision inverts two adjacent bits
/// after NRZI decoding, and most frames that no slicer decodes have one to three wrong tones
/// (WA8LMF TNC Test CD, aprs-tests). The least reliable decisions, those with the smallest
/// |mark − g × space| when the bit was sampled, are inverted one or two at a time, cheapest
/// first, until the FCS is correct. A repaired frame is kept only if every address is a
/// plausible call sign, it is a UI frame with no layer 3 (control 03, PID F0), as APRS frames
/// are, and its information field holds only characters found in APRS (the test of Dire Wolf). On the CD this adds 10 to 14 frames per track on Tracks 1 and 2; no frame came
/// from 30 minutes of noise. Used by PacketReceiver only for frames that followed a preamble.
enum FrameRepair {
    /// How many of the least reliable tones are candidates.
    static let candidates = 12
    /// At most this many inversions are tried: 12 single and 66 double, so all of them.
    static let maximumTries = 78
    /// Longest frame repaired, in bits (330 bytes, with stuffing).
    static let maximumBits = 330 * 8

    /// tones: the slicer's tone decisions (true = mark) after the flag before the frame,
    /// up to and including the closing flag; margins: their reliabilities; previous: the
    /// tone before the first. Returns the frame without FCS, or nil.
    static func repair(tones: [Bool], margins: [Float], previous: Bool) -> [UInt8]? {
        let n = tones.count - 8                                 // without the closing flag
        guard n >= HDLCDecoder.minimumBytes * 8, n <= maximumBits, margins.count == tones.count else {
            return nil
        }
        // The least reliable tones, not the last one of the frame (its bit pair would
        // reach into the flag); ties go to the earlier tone.
        let weakest = Array((0..<(n - 1)).sorted { (margins[$0], $0) < (margins[$1], $1) }.prefix(candidates))
        // Single and double inversions, cheapest (smallest summed margin) first.
        var tries: [(cost: Float, order: Int, a: Int, b: Int?)] = []
        for i in weakest.indices {
            tries.append((cost: margins[weakest[i]], order: tries.count, a: weakest[i], b: nil))
            for j in (i + 1)..<weakest.count {
                tries.append((cost: margins[weakest[i]] + margins[weakest[j]], order: tries.count,
                              a: weakest[i], b: weakest[j]))
            }
        }
        tries.sort { ($0.cost, $0.order) < ($1.cost, $1.order) }

        var raw = [Bool](repeating: false, count: n)            // NRZI: no change of tone = 1
        var last = previous
        for i in 0..<n {
            raw[i] = tones[i] == last
            last = tones[i]
        }
        for t in tries.prefix(maximumTries) {
            for i in [t.a, t.b].compactMap({ $0 }) { raw[i].toggle(); raw[i + 1].toggle() }
            let candidate = frame(fromRaw: raw)
            for i in [t.a, t.b].compactMap({ $0 }) { raw[i].toggle(); raw[i + 1].toggle() }
            if let candidate, isPlausible(candidate) { return candidate }
        }
        return nil
    }

    /// Unstuffs data bits (as received, between the flags) into a frame with a correct FCS.
    static func frame(fromRaw raw: [Bool]) -> [UInt8]? {
        var bits: [Bool] = []
        bits.reserveCapacity(raw.count)
        var ones = 0
        for bit in raw {
            if bit {
                ones += 1
                if ones > 5 { return nil }                      // a flag or an abort inside
                bits.append(true)
            } else {
                if ones == 5 { ones = 0; continue }             // stuffed 0
                ones = 0
                bits.append(false)
            }
        }
        guard bits.count % 8 == 0,
              (HDLCDecoder.minimumBytes...HDLCDecoder.maximumBytes).contains(bits.count / 8) else { return nil }
        var bytes = [UInt8](repeating: 0, count: bits.count / 8)
        for (i, bit) in bits.enumerated() where bit {
            bytes[i / 8] |= 1 << (i % 8)
        }
        return FrameCheck.verified(bytes)
    }

    /// Bytes found in the information field of real APRS frames: printable ASCII, the Mic-E
    /// characters 1C to 1F and 7F, line feed, carriage return, and 80, 9F, C2, B0 and F8, as in
    /// the sanity test of Dire Wolf. Noise that happens to pass the FCS usually brings others.
    static func isAPRSCharacter(_ byte: UInt8) -> Bool {
        (0x1C...0x7F).contains(byte) || [0x0A, 0x0D, 0x80, 0x9F, 0xC2, 0xB0, 0xF8].contains(byte)
    }

    /// Every address is letters, digits and spaces, there are 2 to 10 of them, the frame is UI
    /// with no layer 3, as every APRS frame is, and its information field has only APRS characters.
    static func isPlausible(_ frame: [UInt8]) -> Bool {
        var i = 0
        for count in 1...10 {
            guard i + 7 <= frame.count else { return false }
            for byte in frame[i..<(i + 6)] {
                let c = byte >> 1
                let ok = (0x41...0x5A).contains(c) || (0x30...0x39).contains(c) || c == 0x20
                if byte & 1 != 0 || !ok { return false }
            }
            let last = frame[i + 6] & 1 != 0
            i += 7
            if last {
                return count >= 2 && i + 1 < frame.count && frame[i] == 0x03 && frame[i + 1] == 0xF0
                    && frame[(i + 2)...].allSatisfy(isAPRSCharacter)
            }
        }
        return false
    }
}
