// PACKET LAYER
//
// AX.25 frames (AX.25 2.2, section 3): addresses, control, protocol ID and information.
//
// Each address is 7 bytes: the call sign in 6 ASCII characters (space padded), each
// shifted left one bit, then a byte holding the SSID in bits 1...4. Bit 7 of that byte is
// the command/response bit for the destination and source, and the "has been repeated"
// bit for a digipeater. Bit 0 is set on the last address only.

import Foundation

struct AX25Address: Equatable, Hashable, Sendable {
    var call: String
    var ssid: Int
    /// For a digipeater: the frame has already been repeated by it ("H" bit).
    var repeated = false

    init(call: String, ssid: Int = 0, repeated: Bool = false) {
        self.call = call.uppercased()
        self.ssid = ssid
        self.repeated = repeated
    }

    /// "VK2APL-9" style text; "VK2APL" for SSID 0.
    init?(_ text: String) {
        let parts = text.split(separator: "-", maxSplits: 1)
        guard let first = parts.first, (1...6).contains(first.count) else { return nil }
        let ssid = parts.count > 1 ? Int(parts[1]) : 0
        guard let ssid, (0...15).contains(ssid) else { return nil }
        self.init(call: String(first), ssid: ssid)
    }

    var text: String { ssid == 0 ? call : "\(call)-\(ssid)" }

    fileprivate init?(_ bytes: ArraySlice<UInt8>) {
        guard bytes.count == 7 else { return nil }
        let chars = bytes.prefix(6).map { Character(Unicode.Scalar($0 >> 1)) }
        call = String(chars).trimmingCharacters(in: [" "])
        let last = bytes[bytes.endIndex - 1]
        ssid = Int((last >> 1) & 0x0F)
        repeated = last & 0x80 != 0
    }

    fileprivate func bytes(highBit: Bool, isLast: Bool) -> [UInt8] {
        let padded = Array((call + "      ").utf8.prefix(6))
        var out = padded.map { $0 << 1 }
        out.append(0x60 | UInt8(ssid & 0x0F) << 1 | (highBit ? 0x80 : 0) | (isLast ? 0x01 : 0))
        return out
    }
}

struct AX25Frame: Equatable, Sendable {
    var destination: AX25Address
    var source: AX25Address
    var path: [AX25Address]
    var control: UInt8 = 0x03                       // UI frame
    var pid: UInt8? = 0xF0                          // no layer 3
    var info: [UInt8]

    init(destination: AX25Address, source: AX25Address, path: [AX25Address] = [],
         control: UInt8 = 0x03, pid: UInt8? = 0xF0, info: [UInt8]) {
        self.destination = destination
        self.source = source
        self.path = path
        self.control = control
        self.pid = pid
        self.info = info
    }

    /// Parses a frame (without its FCS). nil if the addresses are malformed.
    init?(bytes: [UInt8]) {
        var addresses: [AX25Address] = []
        var i = 0
        while true {
            guard i + 7 <= bytes.count, addresses.count < 10,
                  let address = AX25Address(bytes[i..<i + 7]) else { return nil }
            addresses.append(address)
            let last = bytes[i + 6] & 0x01 != 0
            i += 7
            if last { break }
        }
        guard addresses.count >= 2, i < bytes.count else { return nil }
        // Bit 7 means "repeated" only for digipeaters; on the first two it is the C bit.
        addresses[0].repeated = false
        addresses[1].repeated = false
        destination = addresses[0]
        source = addresses[1]
        path = Array(addresses.dropFirst(2))
        control = bytes[i]
        i += 1
        // I frames and UI frames carry a protocol identifier.
        let hasPID = control & 0x01 == 0 || control & 0xEF == 0x03
        if hasPID {
            guard i < bytes.count else { return nil }
            pid = bytes[i]
            i += 1
        } else {
            pid = nil
        }
        info = Array(bytes[i...])
    }

    /// The frame as bytes, without FCS. The destination carries the command bit, as APRS
    /// senders use.
    var bytes: [UInt8] {
        var out = destination.bytes(highBit: true, isLast: false)
        out += source.bytes(highBit: false, isLast: path.isEmpty)
        for (n, digi) in path.enumerated() {
            out += digi.bytes(highBit: digi.repeated, isLast: n == path.count - 1)
        }
        out.append(control)
        if let pid { out.append(pid) }
        return out + info
    }

    var isUI: Bool { control & 0xEF == 0x03 }

    /// The information field as text (Latin-1, so no byte is lost).
    var infoText: String {
        String(info.map { Character(Unicode.Scalar($0)) })
    }

    /// The usual monitor line: "VK2APL-9>APRS,WIDE1-1*,WIDE2-1:..." where * follows the
    /// last digipeater that has repeated the frame.
    var monitorText: String {
        let lastRepeated = path.lastIndex { $0.repeated }
        let hops = path.enumerated().map { n, digi in digi.text + (n == lastRepeated ? "*" : "") }
        let header = ([source.text + ">" + destination.text] + hops).joined(separator: ",")
        return header + ":" + infoText
    }
}
