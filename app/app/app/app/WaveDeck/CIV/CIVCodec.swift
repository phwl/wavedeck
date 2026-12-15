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
        case .sendCW(let text):
            return CIVCode.sendCW + Array((CWText.chunks(text).first ?? "").utf8)
        case .stopCW:
            return CIVCode.sendCW + [0xFF]
        case .selectVFO(let vfo):
            return vfo == .a ? CIVCode.selectVFOA : CIVCode.selectVFOB
        case .equalizeVFOs:
            return CIVCode.equalizeVFOs
        case .exchangeVFOs:
            return CIVCode.exchangeVFOs
        case .readUnselectedVFOFrequency:
            return CIVCode.unselectedVFOFrequency
        case .setUnselectedVFOFrequency(let hz):
            return CIVCode.unselectedVFOFrequency + BCD.frequencyBytes(hz)
        case .vfoMode:
            return CIVCode.vfoMode
        case .selectMemoryGroup(let group):
            return CIVCode.memoryGroup + BCD.levelBytes(group, max: 99)
        case .selectMemoryChannel(let channel):
            return CIVCode.memoryMode + BCD.levelBytes(channel, max: 99)
        case .writeMemory:
            return CIVCode.writeMemory
        case .readMemory(let group, let channel):
            return CIVCode.memoryContents + BCD.levelBytes(group, max: 99) + BCD.levelBytes(channel, max: 99)
        case .readBandStack(let band, let register):
            return CIVCode.bandStack + [band, BCD.intToByte(max(1, min(register, 3)))]
        case .readPosition:
            return CIVCode.position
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
        if frame.matches(CIVCode.unselectedVFOFrequency) {
            let d = frame.data(after: CIVCode.unselectedVFOFrequency)
            if d.count >= 5 { return .unselectedVFOFrequency(hz: BCD.frequency(d.prefix(5))) }
        }
        if frame.matches(CIVCode.memoryContents), let channel = decodeMemory(frame.data(after: CIVCode.memoryContents)) {
            return .memory(channel)
        }
        if frame.matches(CIVCode.bandStack), let entry = decodeBandStack(frame.data(after: CIVCode.bandStack)) {
            return .bandStack(entry)
        }
        if frame.matches(CIVCode.position) {
            return .position(decodePosition(frame.data(after: CIVCode.position)))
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

    // MARK: Memories, band stacking and GPS

    /// Data after `1A 00`: group (2 BCD), channel (2 BCD), then select/split, frequency (5),
    /// mode, filter, data mode, tone and duplex, DSQL, two tones (3+3), DTCS (3), DV code,
    /// offset (3), UR / R1 / R2 (8 each) and the name (16 ASCII). An empty channel has FF
    /// after the channel number.
    static func decodeMemory(_ d: [UInt8]) -> MemoryChannel? {
        guard d.count >= 5 else { return nil }
        let group = BCD.level(d[0], d[1]), channel = BCD.level(d[2], d[3])
        var entry = MemoryChannel(group: group, channel: channel, frequencyHz: nil, mode: nil, name: "")
        guard d[4] != 0xFF, d.count >= 12 else { return entry }
        let frequency = Array(d[5..<10])
        guard frequency.allSatisfy(BCD.isValid) else { return entry }
        entry.frequencyHz = BCD.frequency(frequency)
        entry.mode = .from(code: d[10])
        if d.count >= 68 {
            let name = d.suffix(16).filter { $0 >= 0x20 && $0 < 0x7F }
            entry.name = String(decoding: name, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        }
        return entry
    }

    /// Data after `1A 01`: band code, register (BCD), frequency (5), mode, filter, data mode, ...
    static func decodeBandStack(_ d: [UInt8]) -> BandStackEntry? {
        guard d.count >= 10 else { return nil }
        let frequency = Array(d[2..<7])
        guard frequency.allSatisfy(BCD.isValid) else { return nil }
        return BandStackEntry(bandCode: d[0], register: BCD.byteToInt(d[1]),
                              frequencyHz: BCD.frequency(frequency), mode: .from(code: d[7]),
                              filter: Int(d[8]), dataMode: d[9] == 0x01)
    }

    /// Data after `23 00`, laid out as in the IC-705 CI-V Reference Guide (MY position data),
    /// with the digit order and the hemisphere and sign bytes of its manual position entry:
    ///   1 ~ 5    latitude   dd mm.mmm 0, then 00 south / 01 north
    ///   6 ~ 11   longitude  0d dd mm.mmm 0 (one leading and one trailing 0), then 00 west / 01 east
    ///   12 ~ 15  altitude   0.1 m steps: 6 digits, 0, sign (0 +, 1 −); FF when there is none
    ///   16 ~ 17  course     1° steps        18 ~ 20  speed  0.1 km/h steps
    ///   21 ~ 27  UTC date and time, yyyymmddHHMMSS
    /// Returns nil when the data is missing or not a plausible position (no fix). Not yet
    /// checked against a radio: see the manual.
    static func decodePosition(_ d: [UInt8]) -> RadioPosition? {
        guard d.count >= 11 else { return nil }
        let lat = BCD.digits(d[0..<4])                       // d d m m m m m 0
        let lon = BCD.digits(d[5..<10])                      // 0 d d d m m m m m 0
        guard lat.count == 8, lon.count == 10, d[4] <= 1, d[10] <= 1 else { return nil }
        let latDegrees = lat[0] * 10 + lat[1]
        let latMinutes = Double(lat[2] * 10_000 + lat[3] * 1_000 + lat[4] * 100 + lat[5] * 10 + lat[6]) / 1_000
        let lonDegrees = lon[0] * 1_000 + lon[1] * 100 + lon[2] * 10 + lon[3]
        let lonMinutes = Double(lon[4] * 10_000 + lon[5] * 1_000 + lon[6] * 100 + lon[7] * 10 + lon[8]) / 1_000
        guard latDegrees <= 90, lonDegrees <= 180, latMinutes < 60, lonMinutes < 60 else { return nil }
        let latitude = (Double(latDegrees) + latMinutes / 60) * (d[4] == 0x01 ? 1 : -1)
        let longitude = (Double(lonDegrees) + lonMinutes / 60) * (d[10] == 0x01 ? 1 : -1)
        var position = RadioPosition(latitude: latitude, longitude: longitude)

        if d.count >= 15, d[11] != 0xFF {
            let a = BCD.digits(d[11..<15])                   // 6 digits, 0, sign
            if a.count == 8 {
                let tenths = a[0..<6].reduce(0) { $0 * 10 + $1 }
                position.altitudeMetres = Double(tenths) / 10 * (a[7] == 1 ? -1 : 1)
            }
        }
        if d.count >= 17, d[15] != 0xFF, BCD.isValid(d[15]), BCD.isValid(d[16]) {
            position.courseDegrees = BCD.level(d[15], d[16])
        }
        if d.count >= 20, d[17] != 0xFF, d[17..<20].allSatisfy(BCD.isValid) {
            position.speedKmh = Double(BCD.byteToInt(d[17]) * 10_000 + BCD.byteToInt(d[18]) * 100 + BCD.byteToInt(d[19])) / 10
        }
        if d.count >= 27, d[20..<27].allSatisfy(BCD.isValid) {
            let t = d[20..<27].map(BCD.byteToInt)
            var parts = DateComponents()
            parts.calendar = Calendar(identifier: .gregorian)
            parts.timeZone = TimeZone(identifier: "UTC")
            parts.year = t[0] * 100 + t[1]
            parts.month = t[2]; parts.day = t[3]
            parts.hour = t[4]; parts.minute = t[5]; parts.second = t[6]
            if parts.year! >= 2000 { position.time = parts.date }
        }
        return position
    }

    /// True if `frame` is the radio's answer to `command`.
    static func isReply(_ frame: CIVFrame, to command: RadioCommand) -> Bool {
        switch command.reply {
        case .data(let code):
            // A radio with no GPS fix answers the position read with NG.
            return frame.matches(code) || (command == .readPosition && frame.matches(CIVCode.notGood))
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
