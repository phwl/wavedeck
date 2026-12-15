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
    static let dd = OperatingMode(code: 0x22, name: "DD")      // IC-9700, 1.2 GHz digital data

    static let known: [OperatingMode] = [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv, .dd]

    /// The mode for a CI-V code; unknown codes get a hex name rather than failing.
    static func from(code: UInt8) -> OperatingMode {
        known.first { $0.code == code } ?? OperatingMode(code: code, name: String(format: "0x%02X", code))
    }
}

/// Levels set with CI-V 14 xx, each 0...255.
enum Level: Hashable, Sendable, CaseIterable {
    case afGain, rfGain, squelch, rfPower
    case pbtInner, pbtOuter, notchPosition, nrLevel, nbLevel       // receiver DSP
    case keySpeed, cwPitch                                          // CW
    case compressorLevel, voxGain, monitorLevel                     // transmit audio

    var code: [UInt8] {
        switch self {
        case .afGain: return CIVCode.afGain
        case .rfGain: return CIVCode.rfGain
        case .squelch: return CIVCode.squelch
        case .rfPower: return CIVCode.rfPower
        case .pbtInner: return CIVCode.pbtInner
        case .pbtOuter: return CIVCode.pbtOuter
        case .notchPosition: return CIVCode.notchPosition
        case .nrLevel: return CIVCode.nrLevel
        case .nbLevel: return CIVCode.nbLevel
        case .keySpeed: return CIVCode.keySpeed
        case .cwPitch: return CIVCode.cwPitch
        case .compressorLevel: return CIVCode.compressorLevel
        case .voxGain: return CIVCode.voxGain
        case .monitorLevel: return CIVCode.monitorLevel
        }
    }

    /// Read every poll; the others are read less often (see RadioController).
    static let main: [Level] = [.afGain, .rfGain, .squelch, .rfPower]
    static let receiverDSP: [Level] = [.pbtInner, .pbtOuter, .notchPosition, .nrLevel, .nbLevel]
    static let transmitAudio: [Level] = [.keySpeed, .cwPitch, .compressorLevel, .voxGain, .monitorLevel]

    /// The value at the centre of a centred control (Twin PBT, notch position).
    static let centre = 128

    /// CW keying speed in words per minute for a 0...255 level (6 ... 48 WPM), and back.
    static func wordsPerMinute(_ value: Int) -> Int {
        6 + Int((Double(min(max(value, 0), 255)) * 42 / 255).rounded())
    }
    static func keySpeedValue(wordsPerMinute wpm: Int) -> Int {
        Int((Double(min(max(wpm, 6), 48) - 6) * 255 / 42).rounded())
    }

    /// CW pitch in Hz for a 0...255 level (300 ... 900 Hz, 600 Hz at 128).
    static func cwPitchHz(_ value: Int) -> Int {
        let v = Double(min(max(value, 0), 255))
        let hz = v <= 128 ? 300 + v * 300 / 128 : 600 + (v - 128) * 300 / 127
        return Int((hz / 5).rounded()) * 5
    }

    /// Speech compressor level 0 ... 10 for a 0...255 level.
    static func compressorStep(_ value: Int) -> Int {
        Int((Double(min(max(value, 0), 255)) * 10 / 255).rounded())
    }
}

/// Meters read with CI-V 15 xx, each 0...255 raw.
enum Meter: Hashable, Sendable, CaseIterable {
    case s, power, swr, alc
    case supplyVoltage, supplyCurrent       // Vd, Id

    var code: [UInt8] {
        switch self {
        case .s: return CIVCode.sMeter
        case .power: return CIVCode.powerMeter
        case .swr: return CIVCode.swrMeter
        case .alc: return CIVCode.alcMeter
        case .supplyVoltage: return CIVCode.supplyVoltage
        case .supplyCurrent: return CIVCode.supplyCurrent
        }
    }
}

/// Receiver functions that are read and set with one data byte.
enum RadioFunction: Hashable, Sendable, CaseIterable {
    case preamp, attenuator, agc, noiseBlanker, noiseReduction, rit, repeaterTone, toneSquelch
    case autoNotch, manualNotch, notchWidth                     // notch filters
    case compressor, monitor, vox, breakIn                      // transmit audio and CW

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
        case .autoNotch: return CIVCode.autoNotch
        case .manualNotch: return CIVCode.manualNotch
        case .notchWidth: return CIVCode.notchWidth
        case .compressor: return CIVCode.compressor
        case .monitor: return CIVCode.monitor
        case .vox: return CIVCode.vox
        case .breakIn: return CIVCode.breakIn
        }
    }

    static let receiver: [RadioFunction] = [.preamp, .attenuator, .agc, .noiseBlanker, .noiseReduction, .rit,
                                            .autoNotch, .manualNotch, .notchWidth]
    static let repeater: [RadioFunction] = [.repeaterTone, .toneSquelch]
    static let transmitAudio: [RadioFunction] = [.compressor, .monitor, .vox, .breakIn]
}

/// Manual notch width (CI-V 16 57).
enum NotchWidth: UInt8, Hashable, Sendable, CaseIterable {
    case wide = 0, mid = 1, narrow = 2

    var name: String {
        switch self {
        case .wide: return "WIDE"
        case .mid: return "MID"
        case .narrow: return "NAR"
        }
    }
}

/// CW break-in (CI-V 16 47). Text sent with CI-V 17 is only keyed with break-in on (or PTT).
enum BreakIn: UInt8, Hashable, Sendable, CaseIterable {
    case off = 0, semi = 1, full = 2

    var name: String {
        switch self {
        case .off: return "OFF"
        case .semi: return "SEMI"
        case .full: return "FULL"
        }
    }
}

/// The two VFOs (CI-V 07 00 / 07 01).
enum VFO: Hashable, Sendable {
    case a, b

    var name: String { self == .a ? "A" : "B" }
}

/// Text for CI-V 17 (send CW): the characters the radio accepts, at most 30 a command.
enum CWText {
    static let maximumLength = 30
    /// 0-9, A-Z, a-z, space, ' ( ) + " , - / : = ? @ and ^ (no space between two characters,
    /// for prosigns such as ^AR).
    static let allowed = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz '()+\",-/:=?@^")

    /// The text with characters the radio would refuse dropped, in pieces of at most 30.
    static func chunks(_ text: String) -> [String] {
        let kept = Array(text.filter { allowed.contains($0) })
        return stride(from: 0, to: kept.count, by: maximumLength).map {
            String(kept[$0..<min($0 + maximumLength, kept.count)])
        }
    }
}

/// The radio's own position, from its GPS receiver (CI-V 23 00).
struct RadioPosition: Equatable, Sendable {
    var latitude: Double                // degrees, south negative
    var longitude: Double               // degrees, west negative
    var altitudeMetres: Double?
    var courseDegrees: Int?
    var speedKmh: Double?
    var time: Date?                     // the fix's UTC date and time
}

/// One memory channel as the radio reports it (CI-V 1A 00); empty channels have no frequency.
struct MemoryChannel: Equatable, Sendable, Identifiable {
    var group: Int
    var channel: Int
    var frequencyHz: Int?
    var mode: OperatingMode?
    var name: String

    var id: Int { group * 1000 + channel }
    var isEmpty: Bool { frequencyHz == nil }
}

/// One band stacking register (CI-V 1A 01): the radio's three most recent settings on a band.
struct BandStackEntry: Equatable, Sendable {
    var bandCode: UInt8
    var register: Int                   // 1 (newest) ... 3
    var frequencyHz: Int
    var mode: OperatingMode
    var filter: Int
    var dataMode: Bool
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

/// A menu item reached with CI-V 1A 05: its two-byte number (BCD, e.g. 01 18 for item 0118).
struct MenuItem: Hashable, Sendable {
    let high: UInt8
    let low: UInt8

    init(_ high: UInt8, _ low: UInt8) {
        self.high = high
        self.low = low
    }

    var bytes: [UInt8] { [high, low] }
}

/// Where the radio takes its transmit audio from (MOD Input), as the value of its menu item.
/// The values and their names differ from radio to radio (on the IC-705 3 is WLAN, on the
/// IC-9700 and IC-7610 5 is LAN), so the radio profile names them.
struct ModSource: Hashable, Sendable {
    let value: UInt8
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
    var receiver: UInt8 = 0  // 00 main, 01 sub (the IC-9700 can send either)

    var isMainReceiver: Bool { receiver == 0 }
}
