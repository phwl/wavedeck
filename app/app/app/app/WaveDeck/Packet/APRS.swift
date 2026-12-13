// PACKET LAYER
//
// APRS reports carried in AX.25 UI frames (APRS Protocol Reference 1.0.1, and the
// 1.1 and 1.2 addenda). Decoded here:
//   ! =        position without timestamp       / @   position with timestamp
//   ` ' 1C 1D  Mic-E position (latitude in the destination call sign)
//   ;          object        )   item
//   :          message       >   status
//   }          third-party traffic (the inner report is decoded instead)
// Positions may be uncompressed ("3351.20S/15112.40E>") or compressed (base 91).
// Anything else is kept as text. APRSEncoder makes position reports for sending.

import Foundation

struct APRSPosition: Equatable, Sendable {
    var latitude: Double
    var longitude: Double
    var symbolTable: Character
    var symbolCode: Character
    var courseDegrees: Int? = nil
    var speedKnots: Double? = nil
    var comment = ""
}

enum APRSPacket: Equatable, Sendable {
    case position(APRSPosition)
    case object(name: String, alive: Bool, APRSPosition)
    case item(name: String, alive: Bool, APRSPosition)
    case message(addressee: String, text: String, id: String?)
    case status(String)
    case other(String)

    var position: APRSPosition? {
        switch self {
        case .position(let p), .object(_, _, let p), .item(_, _, let p): return p
        default: return nil
        }
    }
}

/// One APRS report: who it is about, and what it says.
struct APRSReport: Equatable, Sendable {
    /// The station that sent it; for third-party traffic, the original sender.
    let source: String
    let packet: APRSPacket

    init(frame: AX25Frame) {
        self.init(source: frame.source.text, destination: frame.destination.call, info: frame.info)
    }

    init(source: String, destination: String, info: [UInt8]) {
        if info.first == UInt8(ascii: "}"), let inner = Self.thirdParty(Array(info.dropFirst())) {
            self = inner
            return
        }
        self.source = source
        packet = APRSParser.parse(info, destination: destination)
    }

    /// The report inside third-party traffic: "SOURCE>DEST,PATH:information".
    private static func thirdParty(_ body: [UInt8]) -> APRSReport? {
        guard let colon = body.firstIndex(of: UInt8(ascii: ":")),
              let arrow = body.firstIndex(of: UInt8(ascii: ">")), arrow < colon else { return nil }
        let source = APRSParser.text(body[..<arrow])
        let header = APRSParser.text(body[(arrow + 1)..<colon])
        let destination = String(header.split(separator: ",").first ?? "")
        let call = String(destination.split(separator: "-").first ?? "")
        return APRSReport(source: source, destination: call, info: Array(body[(colon + 1)...]))
    }
}

enum APRSParser {

    static func parse(_ info: [UInt8], destination: String) -> APRSPacket {
        guard let first = info.first else { return .other("") }
        switch Character(Unicode.Scalar(first)) {
        case "!", "=":
            if let p = position(info, at: 1) { return .position(p) }
        case "/", "@":
            if let p = position(info, at: 8) { return .position(p) }      // after a 7-character time
        case "`", "'", "\u{1C}", "\u{1D}":
            if let p = micE(info, destination: destination) { return .position(p) }
        case ";":
            if info.count > 18, let p = position(info, at: 18) {
                let name = text(info[1..<10]).trimmingCharacters(in: .whitespaces)
                return .object(name: name, alive: info[10] == UInt8(ascii: "*"), p)
            }
        case ")":
            let end = min(info.count, 11)
            if let mark = info[1..<end].firstIndex(where: { $0 == UInt8(ascii: "!") || $0 == UInt8(ascii: "_") }),
               mark >= 4, let p = position(info, at: mark + 1) {
                return .item(name: text(info[1..<mark]), alive: info[mark] == UInt8(ascii: "!"), p)
            }
        case ":":
            if info.count >= 11, info[10] == UInt8(ascii: ":") {
                let addressee = text(info[1..<10]).trimmingCharacters(in: .whitespaces)
                var body = text(info[11...])
                var id: String?
                if let brace = body.lastIndex(of: "{") {
                    // "{12" or, with an APRS 1.1 reply-ack, "{12}AB": the number is before "}".
                    id = String(body[body.index(after: brace)...].prefix { $0 != "}" })
                    body = String(body[..<brace])
                }
                return .message(addressee: addressee, text: body, id: id)
            }
        case ">":
            return .status(text(info.dropFirst()))
        default:
            break
        }
        return .other(text(info))
    }

    // MARK: Positions

    static func position(_ d: [UInt8], at i: Int) -> APRSPosition? {
        guard i < d.count else { return nil }
        let first = d[i]
        if (0x30...0x39).contains(first) || first == 0x20 { return uncompressed(d, at: i) }
        return compressed(d, at: i)
    }

    /// "DDMM.mmN" + table + "DDDMM.mmE" + code, then an optional "CCC/SSS" and a comment.
    /// Spaces in place of digits (position ambiguity) are read as 0.
    static func uncompressed(_ d: [UInt8], at i: Int) -> APRSPosition? {
        guard d.count >= i + 19 else { return nil }
        let latText = text(d[i..<i + 8]).replacingOccurrences(of: " ", with: "0")
        let lonText = text(d[(i + 9)..<(i + 18)]).replacingOccurrences(of: " ", with: "0")
        guard let lat = coordinate(latText, degreeDigits: 2, positive: "N", negative: "S"),
              let lon = coordinate(lonText, degreeDigits: 3, positive: "E", negative: "W") else { return nil }
        let code = Character(Unicode.Scalar(d[i + 18]))
        var p = APRSPosition(latitude: lat, longitude: lon,
                             symbolTable: Character(Unicode.Scalar(d[i + 8])), symbolCode: code)
        var comment = text(d[(i + 19)...])
        if code != "_", let courseSpeed = courseAndSpeed(comment) {          // "_" is weather
            p.courseDegrees = courseSpeed.course
            p.speedKnots = courseSpeed.knots
            comment = String(comment.dropFirst(7))
        }
        p.comment = comment.trimmingCharacters(in: .whitespaces)
        return p
    }

    /// "3351.20S" (2 degree digits) or "15112.40E" (3) to signed decimal degrees.
    static func coordinate(_ s: String, degreeDigits: Int, positive: Character, negative: Character) -> Double? {
        guard s.count == degreeDigits + 6, let hemisphere = s.last,
              hemisphere == positive || hemisphere == negative else { return nil }
        let body = s.dropLast()
        guard let degrees = Double(body.prefix(degreeDigits)),
              let minutes = Double(body.dropFirst(degreeDigits)), minutes < 60 else { return nil }
        let value = degrees + minutes / 60
        guard value <= (degreeDigits == 2 ? 90 : 180) else { return nil }
        return hemisphere == negative ? -value : value
    }

    /// "088/036" at the start of a comment: course in degrees and speed in knots.
    static func courseAndSpeed(_ comment: String) -> (course: Int?, knots: Double)? {
        let chars = Array(comment.prefix(7))
        guard chars.count == 7, chars[3] == "/",
              let course = Int(String(chars[0..<3])), let speed = Int(String(chars[4..<7])) else { return nil }
        return ((1...360).contains(course) ? course : nil, Double(speed))
    }

    /// Table, 4 + 4 base-91 characters of latitude and longitude, code, course/speed, type.
    static func compressed(_ d: [UInt8], at i: Int) -> APRSPosition? {
        guard d.count >= i + 13,
              let y = base91(d[(i + 1)..<(i + 5)]), let x = base91(d[(i + 5)..<(i + 9)]) else { return nil }
        let lat = 90 - Double(y) / 380_926
        let lon = -180 + Double(x) / 190_463
        guard abs(lat) <= 90, abs(lon) <= 180 else { return nil }
        var p = APRSPosition(latitude: lat, longitude: lon,
                             symbolTable: Character(Unicode.Scalar(d[i])),
                             symbolCode: Character(Unicode.Scalar(d[i + 9])))
        let c = Int(d[i + 10]) - 33
        let s = Int(d[i + 11]) - 33
        if d[i + 10] != 0x20, (0...89).contains(c), s >= 0 {
            p.courseDegrees = c == 0 ? nil : c * 4
            p.speedKnots = pow(1.08, Double(s)) - 1
        }
        p.comment = text(d[(i + 13)...]).trimmingCharacters(in: .whitespaces)
        return p
    }

    static func base91<C: Collection>(_ chars: C) -> Int? where C.Element == UInt8 {
        var value = 0
        for c in chars {
            guard (33...123).contains(c) else { return nil }
            value = value * 91 + Int(c) - 33
        }
        return value
    }

    /// Mic-E: latitude, north/south, longitude offset and east/west in the six characters of
    /// the destination call sign; longitude, speed, course and symbol in the information field.
    static func micE(_ d: [UInt8], destination: String) -> APRSPosition? {
        let dest = Array(destination.utf8)
        guard dest.count >= 6, d.count >= 9 else { return nil }
        var digits: [Int] = []
        for c in dest.prefix(6) {
            switch c {
            case 0x30...0x39: digits.append(Int(c) - 0x30)          // 0...9
            case 0x41...0x4A: digits.append(Int(c) - 0x41)          // A...J
            case 0x50...0x59: digits.append(Int(c) - 0x50)          // P...Y
            case 0x4B, 0x4C, 0x5A: digits.append(0)                 // K, L, Z: ambiguity
            default: return nil
            }
        }
        let flag = { (c: UInt8) in (0x50...0x5A).contains(c) }       // P...Z
        var lat = Double(digits[0] * 10 + digits[1])
            + (Double(digits[2] * 10 + digits[3]) + Double(digits[4] * 10 + digits[5]) / 100) / 60
        if !flag(dest[3]) { lat = -lat }

        var degrees = Int(d[1]) - 28 + (flag(dest[4]) ? 100 : 0)
        if (180...189).contains(degrees) { degrees -= 80 } else if (190...199).contains(degrees) { degrees -= 190 }
        var minutes = Int(d[2]) - 28
        if minutes >= 60 { minutes -= 60 }
        let hundredths = Int(d[3]) - 28
        guard (0...179).contains(degrees), (0...59).contains(minutes), (0...99).contains(hundredths) else { return nil }
        var lon = Double(degrees) + (Double(minutes) + Double(hundredths) / 100) / 60
        if flag(dest[5]) { lon = -lon }
        guard abs(lat) <= 90 else { return nil }

        let sp = Int(d[4]) - 28, dc = Int(d[5]) - 28, se = Int(d[6]) - 28
        var speed = sp * 10 + dc / 10
        var course = (dc % 10) * 100 + se
        if speed >= 800 { speed -= 800 }
        if course >= 400 { course -= 400 }

        var p = APRSPosition(latitude: lat, longitude: lon,
                             symbolTable: Character(Unicode.Scalar(d[8])),
                             symbolCode: Character(Unicode.Scalar(d[7])))
        p.courseDegrees = (1...360).contains(course) ? course : nil
        p.speedKnots = speed >= 0 ? Double(speed) : nil
        p.comment = d.count > 9 ? text(d[9...]).trimmingCharacters(in: .whitespaces) : ""
        return p
    }

    // MARK: Messages

    /// What a message's text means: an acknowledgement ("ack12"), a rejection ("rej12"),
    /// or ordinary text (with its number, if the sender wants an acknowledgement).
    static func messageKind(text: String, number: String?) -> APRSMessageKind {
        if number == nil, text.count > 3 {
            let prefix = text.prefix(3).lowercased()
            let rest = String(text.dropFirst(3).prefix { $0 != "}" }).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty, rest.count <= 5, rest.allSatisfy({ $0.isLetter || $0.isNumber }) {
                if prefix == "ack" { return .ack(rest) }
                if prefix == "rej" { return .reject(rest) }
            }
        }
        return .text(text, number: number)
    }

    // MARK: Text

    /// Bytes as Latin-1 text, so that no byte is lost.
    static func text<C: Collection>(_ bytes: C) -> String where C.Element == UInt8 {
        String(bytes.map { Character(Unicode.Scalar($0)) })
    }
}

enum APRSMessageKind: Equatable, Sendable {
    case text(String, number: String?)
    case ack(String)
    case reject(String)
}

enum APRSEncoder {

    /// Longest message text allowed by APRS.
    static let maximumMessageLength = 67

    /// A position report without timestamp: "!3351.20S/15112.40E>comment", or with "="
    /// first from a station that can receive messages. The comment is limited to 43
    /// printable ASCII characters.
    static func position(latitude: Double, longitude: Double,
                         symbolTable: Character, symbolCode: Character, comment: String,
                         messaging: Bool = false) -> String {
        let clean = printable(comment, excluding: "|~")
        return (messaging ? "=" : "!") + coordinate(latitude, degreeDigits: 2, positive: "N", negative: "S")
            + String(symbolTable)
            + coordinate(longitude, degreeDigits: 3, positive: "E", negative: "W")
            + String(symbolCode)
            + String(clean.prefix(43))
    }

    /// A message: ":VK2XYZ-9 :text{12". The addressee is padded to nine characters; the
    /// number asks for an acknowledgement.
    static func message(to addressee: String, text: String, number: String?) -> String {
        let clean = String(printable(text, excluding: "|~{").prefix(maximumMessageLength))
        let suffix = number.map { "{" + $0 } ?? ""
        return ":" + padded(addressee) + ":" + clean + suffix
    }

    /// The acknowledgement of message `number`: ":VK2XYZ-9 :ack12".
    static func ack(to addressee: String, number: String) -> String {
        ":" + padded(addressee) + ":ack" + number
    }

    private static func padded(_ addressee: String) -> String {
        addressee.uppercased().padding(toLength: 9, withPad: " ", startingAt: 0)
    }

    private static func printable(_ text: String, excluding: String) -> String {
        text.filter { $0.isASCII && ($0.asciiValue ?? 0) >= 0x20 && !excluding.contains($0) }
    }

    /// Degrees and minutes to two decimals: -33.8533 -> "3351.20S".
    static func coordinate(_ value: Double, degreeDigits: Int, positive: Character, negative: Character) -> String {
        let hundredths = Int((abs(value) * 6000).rounded())         // hundredths of a minute
        let degrees = hundredths / 6000
        let minutes = hundredths % 6000
        let text = String(format: "%0\(degreeDigits)d%02d.%02d", degrees, minutes / 100, minutes % 100)
        return text + String(value < 0 ? negative : positive)
    }
}
