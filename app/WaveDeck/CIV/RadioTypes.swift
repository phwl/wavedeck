// CI-V CODEC LAYER
// Plain value types that describe the radio. Every layer above this one may use them.

import Foundation

/// Operating mode, with its CI-V code. Codes from wfview's rigs/IC-705.rig.
struct OperatingMode: Hashable, Sendable {
    let code: UInt8
    let name: String

    static let lsb = OperatingMode(code: 0x00, name: "LSB")
    static let usb = OperatingMode(code: 0x01, name: "USB")
    static let am = OperatingMode(code: 0x02, name: "AM")
    static let cw = OperatingMode(code: 0x03, name: "CW")
    static let rtty = OperatingMode(code: 0x04, name: "RTTY")
    static let fm = OperatingMode(code: 0x05, name: "FM")
    static let wfm = OperatingMode(code: 0x06, name: "WFM")
    static let cwReverse = OperatingMode(code: 0x07, name: "CW-R")
    static let rttyReverse = OperatingMode(code: 0x08, name: "RTTY-R")
    static let dv = OperatingMode(code: 0x17, name: "DV")

    static let known: [OperatingMode] = [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv]

    /// The mode for a CI-V code; unknown codes get a hex name rather than failing.
    static func from(code: UInt8) -> OperatingMode {
        known.first { $0.code == code } ?? OperatingMode(code: code, name: String(format: "0x%02X", code))
    }
}

/// Levels set with CI-V 14 xx, each 0...255.
enum Level: Hashable, Sendable, CaseIterable {
    case afGain, rfGain, squelch, rfPower

    var code: [UInt8] {
        switch self {
        case .afGain: return CIVCode.afGain
        case .rfGain: return CIVCode.rfGain
        case .squelch: return CIVCode.squelch
        case .rfPower: return CIVCode.rfPower
        }
    }
}

/// Meters read with CI-V 15 xx, each 0...255 raw.
enum Meter: Hashable, Sendable, CaseIterable {
    case s, power, swr, alc

    var code: [UInt8] {
        switch self {
        case .s: return CIVCode.sMeter
        case .power: return CIVCode.powerMeter
        case .swr: return CIVCode.swrMeter
        case .alc: return CIVCode.alcMeter
        }
    }
}

/// Receiver functions that are read and set with one data byte.
enum RadioFunction: Hashable, Sendable, CaseIterable {
    case preamp, attenuator, agc, noiseBlanker, noiseReduction, rit, repeaterTone, toneSquelch

    var code: [UInt8] {
        switch self {
        case .preamp: return CIVCode.preamp
        case .attenuator: return CIVCode.attenuator
        case .agc: return CIVCode.agc
        case .noiseBlanker: return CIVCode.noiseBlanker
        case .noiseReduction: return CIVCode.noiseReduction
        case .rit: return CIVCode.ritOn
        case .repeaterTone: return CIVCode.repeaterTone
        case .toneSquelch: return CIVCode.toneSquelch
        }
    }
}

/// Repeater shift (CI-V 0F). The same command also reports split on/off.
enum Duplex: UInt8, Hashable, Sendable, CaseIterable {
    case splitOff = 0x00, splitOn = 0x01, simplex = 0x10, minus = 0x11, plus = 0x12

    /// The three choices offered for repeater work.
    static let choices: [Duplex] = [.simplex, .minus, .plus]

    var name: String {
        switch self {
        case .simplex, .splitOff: return "SIMP"
        case .minus: return "DUP−"
        case .plus: return "DUP+"
        case .splitOn: return "SPLIT"
        }
    }
}

/// AGC time constant (CI-V 16 12).
enum AGCSpeed: UInt8, Hashable, Sendable, CaseIterable {
    case fast = 1, mid = 2, slow = 3

    var name: String {
        switch self {
        case .fast: return "FAST"
        case .mid: return "MID"
        case .slow: return "SLOW"
        }
    }
}

/// Where the radio takes its transmit audio from (SET > Connectors > MOD Input).
/// Audio sent over Wi-Fi is only used when this is WLAN.
enum ModSource: UInt8, Hashable, Sendable, CaseIterable {
    case mic = 0, usb = 1, micAndUSB = 2, wlan = 3

    var name: String {
        switch self {
        case .mic: return "MIC"
        case .usb: return "USB"
        case .micAndUSB: return "MIC,USB"
        case .wlan: return "WLAN"
        }
    }
}

enum ScopeSpeed: UInt8, Hashable, Sendable, CaseIterable {
    case fast = 0, mid = 1, slow = 2
}

enum ScopeMode: UInt8, Hashable, Sendable, CaseIterable {
    case center = 0, fixed = 1, scrollCenter = 2, scrollFixed = 3
}

/// One `27 00` message: a whole sweep, or one part of a sweep.
struct ScopeWavePart: Sendable {
    struct Header: Sendable {
        let mode: ScopeMode
        let lowerEdgeHz: Int
        let upperEdgeHz: Int
        let outOfRange: Bool
    }

    let part: Int            // 1...parts
    let parts: Int
    let header: Header?      // only in part 1
    let pixels: [UInt8]      // amplitudes; empty in a USB part 1
}
