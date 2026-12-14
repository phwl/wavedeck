// CI-V CODEC LAYER — public interface
//
// Translates between RadioCommand / RadioMessage and CI-V frames.
// Pure functions: no state, no networking, no threads, so it is easy to unit-test.
//
// To add a command:  add a case to RadioCommand, then a line in body(for:).
// To add a reply:    add a case to RadioMessage, then a branch in decode(_:).

import Foundation

enum CIVCodec {

    // MARK: Encoding

    /// A complete frame for `command`, ready for RadioLink.sendCIV.
    static func encode(_ command: RadioCommand, to radio: UInt8, from controller: UInt8) -> [UInt8] {
        CIVFrame(to: radio, from: controller, body: body(for: command)).encoded
    }

    static func body(for command: RadioCommand) -> [UInt8] {
        let main = [CIVCode.mainReceiver]
        switch command {
        case .readFrequency:
            return CIVCode.readFrequency
        case .readMode:
            return CIVCode.readMode
        case .setFrequency(let hz):
            return CIVCode.setFrequency + BCD.frequencyBytes(hz)
        case .setMode(let mode, let filter):
            return CIVCode.setMode + [mode.code, UInt8(clamping: filter)]
        case .readLevel(let level):
            return level.code
        case .setLevel(let level, let value):
            return level.code + BCD.levelBytes(value)
        case .readMeter(let meter):
            return meter.code
        case .readTransmit:
            return CIVCode.transmit
        case .setTransmit(let on):
            return CIVCode.transmit + [on ? 0x01 : 0x00]
        case .readFunction(let function):
            return function.code
        case .setFunction(let function, let value):
            return function.code + [value]
        case .readRITOffset:
            return CIVCode.ritOffset
        case .setRITOffset(let hz):
            let size = min(abs(hz), 9999)
            return CIVCode.ritOffset + [BCD.intToByte(size % 100), BCD.intToByte(size / 100), hz < 0 ? 0x01 : 0x00]
        case .readTransceiverID:
            return CIVCode.transceiverID
        case .selectMainBand:
            return CIVCode.selectMainBand
        case .readBandSelection:
            return CIVCode.bandSelection
        case .readSatelliteMode:
            return CIVCode.satelliteMode
        case .selectMainScope:
            return CIVCode.scopeReceiver + main
        case .readDataMode:
            return CIVCode.dataMode
        case .setDataMode(let on, let filter):
            return CIVCode.dataMode + (on ? [0x01, UInt8(clamping: max(1, min(filter, 3)))] : [0x00, 0x00])
        case .readDuplex:
            return CIVCode.duplex
        case .setDuplex(let duplex):
            return CIVCode.duplex + [duplex.rawValue]
        case .readDuplexOffset:
            return CIVCode.readDuplexOffset
        case .setDuplexOffset(let hz):
            // The frequency's 5 BCD bytes without the 1/10 Hz byte and the top byte.
            return CIVCode.setDuplexOffset + Array(BCD.frequencyBytes(max(0, hz))[1...3])
        case .readToneFrequency:
            return CIVCode.toneFrequency
        case .setToneFrequency(let tenths):
            let t = max(0, min(tenths, 9999))
            return CIVCode.toneFrequency + [0x00, BCD.intToByte(t / 100), BCD.intToByte(t % 100)]
        case .readMenu(let item):
            return CIVCode.menuSetting + item.bytes
        case .setMenu(let item, let value):
            return CIVCode.menuSetting + item.bytes + [value]
        case .scope(let on):
            return CIVCode.scopeOnOff + [on ? 0x01 : 0x00]
        case .scopeDataOutput(let on):
            return CIVCode.scopeDataOutput + [on ? 0x01 : 0x00]
        case .readScopeMode:
            return CIVCode.scopeMode + main
        case .setScopeMode(let mode):
            return CIVCode.scopeMode + main + [mode.rawValue]
        case .readScopeSpan:
            return CIVCode.scopeSpan + main
        case .setScopeSpan(let halfSpanHz):
            return CIVCode.scopeSpan + main + BCD.frequencyBytes(halfSpanHz)
        case .readScopeRef:
            return CIVCode.scopeRef + main
        case .setScopeRef(let dB):
            let tenths = Int((abs(dB) * 10).rounded())
            return CIVCode.scopeRef + main + BCD.levelBytes(tenths, max: 9999) + [dB < 0 ? 0x01 : 0x00]
        case .readScopeSpeed:
            return CIVCode.scopeSpeed + main
        case .setScopeSpeed(let speed):
            return CIVCode.scopeSpeed + main + [speed.rawValue]
        case .raw(let bytes):
            return bytes
        }
    }

    // MARK: Decoding

    static func decode(_ frame: CIVFrame) -> RadioMessage {
        if frame.matches(CIVCode.scopeWaveData), let part = decodeScope(frame.data(after: CIVCode.scopeWaveData)) {
            return .scopeWave(part)
        }
        if frame.matches(CIVCode.readFrequency) || frame.matches(CIVCode.frequencyReport) {
            let d = Array(frame.body.dropFirst())
            if d.count >= 5 { return .frequency(hz: BCD.frequency(d.prefix(5))) }
        }
        if frame.matches(CIVCode.readMode) || frame.matches(CIVCode.modeReport) {
            let d = Array(frame.body.dropFirst())
            if let code = d.first {
                return .mode(.from(code: code), filter: d.count > 1 ? Int(d[1]) : 1)
            }
        }
        for level in Level.allCases where frame.matches(level.code) {
            let d = frame.data(after: level.code)
            if d.count >= 2 { return .level(level, value: BCD.level(d[0], d[1])) }
        }
        for meter in Meter.allCases where frame.matches(meter.code) {
            let d = frame.data(after: meter.code)
            if d.count >= 2 { return .meter(meter, raw: BCD.level(d[0], d[1])) }
        }
        if frame.matches(CIVCode.transmit) {
            let d = frame.data(after: CIVCode.transmit)
            if let on = d.first { return .transmitting(on != 0) }
        }
        // RIT offset before RIT on/off and DATA mode before MOD input: longer, more specific codes first.
        if frame.matches(CIVCode.ritOffset) {
            let d = frame.data(after: CIVCode.ritOffset)
            if d.count >= 3 {
                let size = BCD.byteToInt(d[1]) * 100 + BCD.byteToInt(d[0])
                return .ritOffset(hz: d[2] == 0x01 ? -size : size)
            }
        }
        if frame.matches(CIVCode.dataMode) {
            let d = frame.data(after: CIVCode.dataMode)
            if let on = d.first {
                return .dataMode(on: on != 0, filter: d.count > 1 ? BCD.byteToInt(d[1]) : 0)
            }
        }
        if frame.matches(CIVCode.toneFrequency) {
            let d = frame.data(after: CIVCode.toneFrequency)
            if d.count >= 3 { return .toneFrequency(tenths: BCD.byteToInt(d[1]) * 100 + BCD.byteToInt(d[2])) }
        }
        if frame.matches(CIVCode.readDuplexOffset) || frame.matches(CIVCode.setDuplexOffset) {
            let d = Array(frame.body.dropFirst())
            if d.count >= 3 { return .duplexOffset(hz: BCD.frequency([0x00] + d.prefix(3) + [0x00])) }
        }
        if frame.matches(CIVCode.duplex) {
            if let b = frame.data(after: CIVCode.duplex).first, let duplex = Duplex(rawValue: b) {
                return .duplex(duplex)
            }
        }
        for function in RadioFunction.allCases where frame.matches(function.code) {
            if let value = frame.data(after: function.code).first {
                return .function(function, value: value)
            }
        }
        if frame.matches(CIVCode.menuSetting) {
            let d = frame.data(after: CIVCode.menuSetting)
            if d.count == 3 {                       // item (2 bytes) and a one-byte value
                return .menuSetting(MenuItem(d[0], d[1]), value: UInt8(BCD.byteToInt(d[2])))
            }
        }
        if let message = decodeScopeSetting(frame) {
            return message
        }
        if frame.matches(CIVCode.transceiverID), let id = frame.data(after: CIVCode.transceiverID).first {
            return .transceiverID(id)
        }
        if frame.matches(CIVCode.bandSelection), let b = frame.data(after: CIVCode.bandSelection).first {
            return .bandSelection(sub: b == 0x01)
        }
        if frame.matches(CIVCode.satelliteMode), let b = frame.data(after: CIVCode.satelliteMode).first {
            return .satelliteMode(b == 0x01)
        }
        if frame.matches(CIVCode.ok) { return .ok }
        if frame.matches(CIVCode.notGood) { return .notGood }
        return .other(frame)
    }

    /// Scope setting replies: code, main/sub byte, data.
    private static func decodeScopeSetting(_ frame: CIVFrame) -> RadioMessage? {
        if frame.matches(CIVCode.scopeMode) {
            let d = frame.data(after: CIVCode.scopeMode)
            if d.count >= 2, let mode = ScopeMode(rawValue: d[1]) { return .scopeMode(mode) }
        }
        if frame.matches(CIVCode.scopeSpan) {
            let d = frame.data(after: CIVCode.scopeSpan)
            if d.count >= 2 { return .scopeSpan(halfSpanHz: BCD.frequency(d.dropFirst().prefix(5))) }
        }
        if frame.matches(CIVCode.scopeRef) {
            let d = frame.data(after: CIVCode.scopeRef)
            if d.count >= 4 {
                let dB = Double(BCD.level(d[1], d[2])) / 10
                return .scopeRef(dB: d[3] != 0 ? -dB : dB)
            }
        }
        if frame.matches(CIVCode.scopeSpeed) {
            let d = frame.data(after: CIVCode.scopeSpeed)
            if d.count >= 2, let speed = ScopeSpeed(rawValue: d[1]) { return .scopeSpeed(speed) }
        }
        return nil
    }

    /// True if `frame` is the radio's answer to `command`.
    static func isReply(_ frame: CIVFrame, to command: RadioCommand) -> Bool {
        switch command.reply {
        case .data(let code): return frame.matches(code)
        case .acknowledgement: return frame.matches(CIVCode.ok) || frame.matches(CIVCode.notGood)
        case .noReply: return false
        }
    }

    // MARK: Scope

    /// Data after `27 00`:
    ///   [0] main/sub  [1] part (BCD)  [2] parts (BCD)
    /// Part 1 continues with: mode, two 5-byte BCD frequencies, out-of-range flag, then pixels.
    ///   Centre mode: centre frequency and half-span.  Other modes: lower and upper edge.
    /// Over the network the IC-705 sends a whole sweep as part 1 of 1;
    /// over USB the pixels follow in parts 2...11.
    static func decodeScope(_ d: [UInt8]) -> ScopeWavePart? {
        guard d.count >= 3 else { return nil }
        let part = BCD.byteToInt(d[1])
        let parts = BCD.byteToInt(d[2])
        let rest = Array(d[3...])

        guard part == 1 else {
            return ScopeWavePart(part: part, parts: parts, header: nil, pixels: rest, receiver: d[0])
        }
        guard rest.count >= 12 else { return nil }

        let mode = ScopeMode(rawValue: rest[0]) ?? .fixed
        let f1 = BCD.frequency(rest[1...5])
        let f2 = BCD.frequency(rest[6...10])
        let header = ScopeWavePart.Header(
            mode: mode,
            lowerEdgeHz: mode == .center ? f1 - f2 : f1,
            upperEdgeHz: mode == .center ? f1 + f2 : f2,
            outOfRange: rest[11] != 0)
        return ScopeWavePart(part: 1, parts: parts, header: header, pixels: Array(rest[12...]), receiver: d[0])
    }
}
