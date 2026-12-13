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
        case .readModInput(let dataMode):
            return dataMode ? CIVCode.dataModInput : CIVCode.dataOffModInput
        case .setModInput(let dataMode, let source):
            return (dataMode ? CIVCode.dataModInput : CIVCode.dataOffModInput) + [source.rawValue]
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
        for (code, dataMode) in [(CIVCode.dataOffModInput, false), (CIVCode.dataModInput, true)]
            where frame.matches(code) {
            let d = frame.data(after: code)
            if let b = d.first, let source = ModSource(rawValue: UInt8(BCD.byteToInt(b))) {
                return .modInput(dataMode: dataMode, source)
            }
        }
        if let message = decodeScopeSetting(frame) {
            return message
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
            return ScopeWavePart(part: part, parts: parts, header: nil, pixels: rest)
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
        return ScopeWavePart(part: 1, parts: parts, header: header, pixels: Array(rest[12...]))
    }
}
