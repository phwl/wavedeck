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

    /// A packet is being received (or its opening flags are being heard).
    var isBusy: Bool {
        recentFlags.count >= flagsForBusy || (busyLatched && inFrame)
    }

    mutating func process(_ bit: Bool) -> [UInt8]? {
        bitCount += 1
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
