// CI-V CODEC LAYER
// Raw CI-V command codes. Only CIVCodec should need these; everything above
// this layer uses RadioCommand and RadioMessage instead.
// Codes come from the IC-705 CI-V reference and wfview's rigs/IC-705.rig.

enum CIVCode {

    // Replies
    static let ok: [UInt8] = [0xFB]
    static let transceiverID: [UInt8] = [0x19, 0x00]       // reply: the model's own ID (A4 = IC-705)
    static let notGood: [UInt8] = [0xFA]

    // Sent by the radio, unasked, when the frequency or mode changes ("CI-V transceive")
    static let frequencyReport: [UInt8] = [0x00]
    static let modeReport: [UInt8] = [0x01]

    // Frequency and mode
    static let readFrequency: [UInt8] = [0x03]
    static let readMode: [UInt8] = [0x04]
    static let setFrequency: [UInt8] = [0x05]   // data: 5 BCD bytes
    static let setMode: [UInt8] = [0x06]        // data: mode, filter

    // Levels (data: 2 BCD bytes, 0000...0255)
    static let afGain: [UInt8] = [0x14, 0x01]
    static let rfGain: [UInt8] = [0x14, 0x02]
    static let squelch: [UInt8] = [0x14, 0x03]
    static let rfPower: [UInt8] = [0x14, 0x0A]
    static let nrLevel: [UInt8] = [0x14, 0x06]
    static let pbtInner: [UInt8] = [0x14, 0x07]              // Twin PBT, 0128 = centre
    static let pbtOuter: [UInt8] = [0x14, 0x08]
    static let cwPitch: [UInt8] = [0x14, 0x09]               // 0000 = 300 Hz, 0128 = 600 Hz, 0255 = 900 Hz
    static let keySpeed: [UInt8] = [0x14, 0x0C]              // 0000 = 6 WPM ... 0255 = 48 WPM
    static let notchPosition: [UInt8] = [0x14, 0x0D]         // 0128 = centre
    static let compressorLevel: [UInt8] = [0x14, 0x0E]       // 0000 ... 0255 = COMP 0 ... 10
    static let nbLevel: [UInt8] = [0x14, 0x12]
    static let monitorLevel: [UInt8] = [0x14, 0x15]
    static let voxGain: [UInt8] = [0x14, 0x16]

    // Meters (reply data: 2 BCD bytes, 0000...0255)
    static let sMeter: [UInt8] = [0x15, 0x02]
    static let powerMeter: [UInt8] = [0x15, 0x11]
    static let swrMeter: [UInt8] = [0x15, 0x12]
    static let alcMeter: [UInt8] = [0x15, 0x13]
    static let supplyVoltage: [UInt8] = [0x15, 0x15]         // Vd
    static let supplyCurrent: [UInt8] = [0x15, 0x16]         // Id

    // Transmit (data: 00 receive, 01 transmit)
    static let transmit: [UInt8] = [0x1C, 0x00]

    // Receiver functions (one data byte each)
    static let attenuator: [UInt8] = [0x11]                  // 00 off, 20 = 20 dB
    static let preamp: [UInt8] = [0x16, 0x02]                // 00 off, 01 P.AMP1, 02 P.AMP2
    static let agc: [UInt8] = [0x16, 0x12]                   // 01 fast, 02 mid, 03 slow
    static let noiseBlanker: [UInt8] = [0x16, 0x22]          // 00 off, 01 on
    static let noiseReduction: [UInt8] = [0x16, 0x40]        // 00 off, 01 on
    static let ritOn: [UInt8] = [0x21, 0x01]                 // 00 off, 01 on
    static let ritOffset: [UInt8] = [0x21, 0x00]             // 2 BCD bytes (LSB first) + sign
    static let dataMode: [UInt8] = [0x1A, 0x06]              // data 00/01, filter 00...03
    static let autoNotch: [UInt8] = [0x16, 0x41]             // 00 off, 01 on
    static let manualNotch: [UInt8] = [0x16, 0x48]           // 00 off, 01 on
    static let notchWidth: [UInt8] = [0x16, 0x57]            // 00 wide, 01 mid, 02 narrow

    // Transmit audio and CW (one data byte each)
    static let compressor: [UInt8] = [0x16, 0x44]            // COMP 00 off, 01 on
    static let monitor: [UInt8] = [0x16, 0x45]               // MONI 00 off, 01 on
    static let vox: [UInt8] = [0x16, 0x46]                   // VOX 00 off, 01 on
    static let breakIn: [UInt8] = [0x16, 0x47]               // 00 off, 01 semi, 02 full
    static let sendCW: [UInt8] = [0x17]                      // up to 30 characters; FF stops sending

    // VFOs and memories
    static let vfoMode: [UInt8] = [0x07]                     // VFO mode (no data)
    static let selectVFOA: [UInt8] = [0x07, 0x00]
    static let selectVFOB: [UInt8] = [0x07, 0x01]
    static let equalizeVFOs: [UInt8] = [0x07, 0xA0]          // A = B
    static let exchangeVFOs: [UInt8] = [0x07, 0xB0]          // A <-> B
    static let unselectedVFOFrequency: [UInt8] = [0x25, 0x01] // 5 BCD bytes (00 would be the selected VFO)
    static let memoryMode: [UInt8] = [0x08]                  // data: channel 0000...0099 (BCD)
    static let memoryGroup: [UInt8] = [0x08, 0xA0]           // data: group 0000...0099
    static let writeMemory: [UInt8] = [0x09]                 // the VFO's contents to the selected channel
    static let memoryContents: [UInt8] = [0x1A, 0x00]        // group (2), channel (2), contents
    static let bandStack: [UInt8] = [0x1A, 0x01]             // band code, register 01...03, contents

    // GPS
    static let position: [UInt8] = [0x23, 0x00]              // the radio's own position (27 bytes)

    // Repeater (FM / DV)
    static let duplex: [UInt8] = [0x0F]                      // 10 simplex, 11 DUP-, 12 DUP+ (00/01 split off/on)
    static let readDuplexOffset: [UInt8] = [0x0C]            // 3 BCD bytes, 100 Hz ... 10 MHz digits
    static let setDuplexOffset: [UInt8] = [0x0D]
    static let repeaterTone: [UInt8] = [0x16, 0x42]          // TONE on/off (encode CTCSS)
    static let toneSquelch: [UInt8] = [0x16, 0x43]           // TSQL on/off
    static let toneFrequency: [UInt8] = [0x1B, 0x00]         // 00, tone ×10 as 2 BCD bytes (e.g. 08 85 = 88.5 Hz)

    // Where the radio takes transmit audio from (SET > Connectors > MOD Input), IC-705
    // menu numbers from the CI-V reference guide / wfview rigs/IC-705.rig.
    // data: 00 MIC, 01 USB, 02 MIC+USB, 03 WLAN
    /// Menu settings: 1A 05 followed by the two-byte item number (which differs from radio to
    /// radio, so the items themselves are in the radio profile) and the value.
    static let menuSetting: [UInt8] = [0x1A, 0x05]

    // Band scope. Settings take a main/sub byte (00 = main) before their data.
    static let scopeWaveData: [UInt8] = [0x27, 0x00]   // radio -> app: one sweep (or part of one)
    static let scopeOnOff: [UInt8] = [0x27, 0x10]      // data: 00 off, 01 on
    static let scopeDataOutput: [UInt8] = [0x27, 0x11] // data: 00 off, 01 send sweeps over CI-V
    static let scopeMode: [UInt8] = [0x27, 0x14]       // data: 00, mode (00 centre ... 03 scroll-F)
    static let scopeSpan: [UInt8] = [0x27, 0x15]       // data: 00, half-span as 5 BCD bytes (Hz)
    static let scopeRef: [UInt8] = [0x27, 0x19]        // data: 00, |dB|×10 as 2 BCD bytes, sign (01 = minus)
    static let scopeSpeed: [UInt8] = [0x27, 0x1A]      // data: 00, speed (00 fast, 01 mid, 02 slow)
    static let scopeReceiver: [UInt8] = [0x27, 0x12]   // data: 00 main scope, 01 sub (IC-9700)
    static let mainReceiver: UInt8 = 0x00

    // Radios with main and sub bands (IC-9700 CI-V Reference Guide). Only the main band
    // transmits, and 25 / 26 reach only the main band.
    static let selectMainBand: [UInt8] = [0x07, 0xD0]
    static let bandSelection: [UInt8] = [0x07, 0xD2]       // reply data: 00 main, 01 sub selected
    static let satelliteMode: [UInt8] = [0x16, 0x5A]       // 00 off, 01 on
}

/// Icom's packed-BCD number formats.
enum BCD {
    /// One byte holding two decimal digits, e.g. 0x42 -> 42.
    static func byteToInt(_ b: UInt8) -> Int {
        Int(b >> 4) * 10 + Int(b & 0x0F)
    }

    /// True if both halves of `b` are decimal digits.
    static func isValid(_ b: UInt8) -> Bool {
        b >> 4 <= 9 && b & 0x0F <= 9
    }

    /// The decimal digits of `bytes`, high half first; empty if any half is not a digit.
    static func digits<C: Collection>(_ bytes: C) -> [Int] where C.Element == UInt8 {
        guard bytes.allSatisfy(isValid) else { return [] }
        return bytes.flatMap { [Int($0 >> 4), Int($0 & 0x0F)] }
    }

    static func intToByte(_ v: Int) -> UInt8 {
        UInt8(((v / 10) % 10) << 4 | (v % 10))
    }

    /// A 0...255 level from 2 BCD bytes, most significant first (e.g. 01 28 -> 128).
    static func level(_ hi: UInt8, _ lo: UInt8) -> Int {
        byteToInt(hi) * 100 + byteToInt(lo)
    }

    /// 2 BCD bytes (4 digits, most significant first) for a 0...255 level, or up to `max`.
    static func levelBytes(_ value: Int, max upper: Int = 255) -> [UInt8] {
        let v = min(max(value, 0), upper)
        return [intToByte(v / 100), intToByte(v % 100)]
    }

    /// Frequency in Hz from BCD bytes, least significant pair first.
    static func frequency<C: Collection>(_ bytes: C) -> Int where C.Element == UInt8 {
        var value = 0
        var scale = 1
        for b in bytes {
            value += byteToInt(b) * scale
            scale *= 100
        }
        return value
    }

    /// BCD bytes, least significant pair first, from a frequency in Hz.
    static func frequencyBytes(_ hz: Int, count: Int = 5) -> [UInt8] {
        var out: [UInt8] = []
        var v = max(0, hz)
        for _ in 0..<count {
            out.append(intToByte(v % 100))
            v /= 100
        }
        return out
    }
}
