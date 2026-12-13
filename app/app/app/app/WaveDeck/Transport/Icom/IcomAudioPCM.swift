// TRANSPORT LAYER
//
// The audio format the app asks the radio for, in both directions: 16-bit signed
// little-endian PCM, mono (codec 0x04, see IcomPacket.AudioOptions).

enum IcomAudioPCM {

    /// -1...1 samples to PCM bytes (values outside the range are clipped).
    static func encode(_ samples: [Float]) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: samples.count * 2)
        for (i, sample) in samples.enumerated() {
            let value = Int16(clamping: Int((max(-1, min(1, sample)) * 32767).rounded()))
            let raw = UInt16(bitPattern: value)
            bytes[2 * i] = UInt8(truncatingIfNeeded: raw)
            bytes[2 * i + 1] = UInt8(truncatingIfNeeded: raw >> 8)
        }
        return bytes
    }

    /// PCM bytes to -1...1 samples (a trailing odd byte is ignored).
    static func decode(_ bytes: [UInt8]) -> [Float] {
        (0..<bytes.count / 2).map { i in
            let raw = UInt16(bytes[2 * i]) | (UInt16(bytes[2 * i + 1]) << 8)
            return Float(Int16(bitPattern: raw)) / 32768
        }
    }
}
