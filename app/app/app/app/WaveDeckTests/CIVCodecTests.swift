// Tests for the CI-V codec layer: frames, BCD, commands and replies.
// Several byte sequences are taken from real IC-705 console logs.

import XCTest
@testable import WaveDeck

final class CIVCodecTests: XCTestCase {

    private func frame(_ bytes: [UInt8]) -> CIVFrame {
        let frames = CIVFrameParser().feed(bytes)
        XCTAssertEqual(frames.count, 1, "expected exactly one frame")
        return frames[0]
    }

    // MARK: BCD

    func testBCDFrequencyRoundTrip() {
        XCTAssertEqual(BCD.frequencyBytes(14_074_000), [0x00, 0x40, 0x07, 0x14, 0x00])
        XCTAssertEqual(BCD.frequency([0x00, 0x40, 0x07, 0x14, 0x00]), 14_074_000)
        XCTAssertEqual(BCD.frequency(BCD.frequencyBytes(439_012_345)), 439_012_345)
    }

    func testBCDLevel() {
        XCTAssertEqual(BCD.levelBytes(128), [0x01, 0x28])
        XCTAssertEqual(BCD.level(0x02, 0x55), 255)
        XCTAssertEqual(BCD.levelBytes(300), [0x02, 0x55], "levels are limited to 255")
    }

    // MARK: Encoding

    func testReceiverFunctionsEncode() {
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.attenuator, value: 0x20)), [0x11, 0x20])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.preamp, value: 2)), [0x16, 0x02, 0x02])
        XCTAssertEqual(CIVCodec.body(for: .readFunction(.agc)), [0x16, 0x12])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.noiseReduction, value: 1)), [0x16, 0x40, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.rit, value: 1)), [0x21, 0x01, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setRITOffset(hz: 120)), [0x21, 0x00, 0x20, 0x01, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setRITOffset(hz: -1234)), [0x21, 0x00, 0x34, 0x12, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setDataMode(on: true, filter: 2)), [0x1A, 0x06, 0x01, 0x02])
        XCTAssertEqual(CIVCodec.body(for: .setDataMode(on: false, filter: 2)), [0x1A, 0x06, 0x00, 0x00])
    }

    func testRepeaterEncodeAndDecode() {
        XCTAssertEqual(CIVCodec.body(for: .setDuplex(.minus)), [0x0F, 0x11])
        XCTAssertEqual(CIVCodec.body(for: .setDuplexOffset(hz: 600_000)), [0x0D, 0x00, 0x60, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setDuplexOffset(hz: 7_600_000)), [0x0D, 0x00, 0x60, 0x07])
        XCTAssertEqual(CIVCodec.body(for: .setToneFrequency(tenths: 885)), [0x1B, 0x00, 0x00, 0x08, 0x85])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.repeaterTone, value: 1)), [0x16, 0x42, 0x01])

        guard case .duplex(let duplex) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x0F, 0x12, 0xFD])) else {
            return XCTFail("expected duplex")
        }
        XCTAssertEqual(duplex, .plus)
        guard case .duplexOffset(let hz) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x0C, 0x00, 0x00, 0x05, 0xFD])) else {
            return XCTFail("expected an offset")
        }
        XCTAssertEqual(hz, 5_000_000)
        guard case .toneFrequency(let tenths) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x1B, 0x00, 0x00, 0x12, 0x73, 0xFD])) else {
            return XCTFail("expected a tone")
        }
        XCTAssertEqual(tenths, 1273)
    }

    func testReceiverFunctionsDecode() {
        guard case .ritOffset(let hz) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x21, 0x00, 0x50, 0x02, 0x01, 0xFD])) else {
            return XCTFail("expected a RIT offset")
        }
        XCTAssertEqual(hz, -250)
        guard case .function(let function, let value) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x16, 0x12, 0x03, 0xFD])) else {
            return XCTFail("expected AGC")
        }
        XCTAssertEqual(function, .agc)
        XCTAssertEqual(value, 3)
        guard case .function(.attenuator, let att) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x11, 0x20, 0xFD])) else {
            return XCTFail("expected the attenuator")
        }
        XCTAssertEqual(att, 0x20)
        guard case .dataMode(let on, let filter) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x1A, 0x06, 0x01, 0x01, 0xFD])) else {
            return XCTFail("expected DATA mode")
        }
        XCTAssertTrue(on)
        XCTAssertEqual(filter, 1)
    }

    func testTransceiverIDEncodeAndDecode() {
        XCTAssertEqual(CIVCodec.encode(.readTransceiverID, to: 0xA4, from: 0xE0),
                       [0xFE, 0xFE, 0xA4, 0xE0, 0x19, 0x00, 0xFD])
        guard case .transceiverID(let id) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA2, 0x19, 0x00, 0xA2, 0xFD])) else {
            return XCTFail("expected a transceiver ID")
        }
        XCTAssertEqual(id, 0xA2)
    }

    /// IC-9700: main band and main scope selected, band selection and satellite mode read,
    /// and sweeps of the sub scope told apart from the main one (IC-9700 CI-V Reference Guide).
    func testMainAndSubBandCommands() {
        XCTAssertEqual(CIVCodec.encode(.selectMainBand, to: 0xA2, from: 0xE0),
                       [0xFE, 0xFE, 0xA2, 0xE0, 0x07, 0xD0, 0xFD])
        XCTAssertEqual(CIVCodec.encode(.selectMainScope, to: 0xA2, from: 0xE0),
                       [0xFE, 0xFE, 0xA2, 0xE0, 0x27, 0x12, 0x00, 0xFD])
        XCTAssertEqual(CIVCodec.encode(.readBandSelection, to: 0xA2, from: 0xE0),
                       [0xFE, 0xFE, 0xA2, 0xE0, 0x07, 0xD2, 0xFD])
        XCTAssertEqual(CIVCodec.encode(.readSatelliteMode, to: 0xA2, from: 0xE0),
                       [0xFE, 0xFE, 0xA2, 0xE0, 0x16, 0x5A, 0xFD])
        XCTAssertEqual(RadioCommand.selectMainBand.reply, .acknowledgement)
        guard case .bandSelection(let sub) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA2, 0x07, 0xD2, 0x01, 0xFD])) else {
            return XCTFail("expected the band selection")
        }
        XCTAssertTrue(sub)
        guard case .satelliteMode(let on) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA2, 0x16, 0x5A, 0x00, 0xFD])) else {
            return XCTFail("expected satellite mode")
        }
        XCTAssertFalse(on)
        // A later part of a sweep: main or sub, part, parts, pixels.
        XCTAssertEqual(CIVCodec.decodeScope([0x01, 0x02, 0x02, 0x10, 0x20])?.isMainReceiver, false)
        XCTAssertEqual(CIVCodec.decodeScope([0x00, 0x02, 0x02, 0x10, 0x20])?.isMainReceiver, true)
    }

    /// MOD Input is a menu setting; the IC-705's items 0118 and 0119 come from its profile.
    func testMenuSettingEncodeAndDecode() {
        let p = RigProfile.ic705
        XCTAssertEqual(CIVCodec.encode(.setMenu(p.voiceModInputItem, value: p.networkModSource.value),
                                       to: 0xA4, from: 0xE0),
                       [0xFE, 0xFE, 0xA4, 0xE0, 0x1A, 0x05, 0x01, 0x18, 0x03, 0xFD])
        XCTAssertEqual(CIVCodec.encode(.readMenu(p.dataModInputItem), to: 0xA4, from: 0xE0),
                       [0xFE, 0xFE, 0xA4, 0xE0, 0x1A, 0x05, 0x01, 0x19, 0xFD])
        guard case .menuSetting(let item, let value) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x1A, 0x05, 0x01, 0x18, 0x00, 0xFD])) else {
            return XCTFail("expected a menu setting reply")
        }
        XCTAssertEqual(item, p.voiceModInputItem)
        XCTAssertEqual(value, 0)
        XCTAssertEqual(p.modSourceName(ModSource(value: value)), "MIC")
        XCTAssertEqual(p.networkAudioName, "WLAN")
    }

    func testEncodeReadFrequency() {
        XCTAssertEqual(CIVCodec.encode(.readFrequency, to: 0xA4, from: 0xE0),
                       [0xFE, 0xFE, 0xA4, 0xE0, 0x03, 0xFD])
    }

    func testEncodeSetFrequency() {
        XCTAssertEqual(CIVCodec.encode(.setFrequency(hz: 14_074_000), to: 0xA4, from: 0xE0),
                       [0xFE, 0xFE, 0xA4, 0xE0, 0x05, 0x00, 0x40, 0x07, 0x14, 0x00, 0xFD])
    }

    func testEncodeLevelsAndPTT() {
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.afGain, value: 128)), [0x14, 0x01, 0x01, 0x28])
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.rfPower, value: 255)), [0x14, 0x0A, 0x02, 0x55])
        XCTAssertEqual(CIVCodec.body(for: .setTransmit(true)), [0x1C, 0x00, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setTransmit(false)), [0x1C, 0x00, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setMode(.usb, filter: 2)), [0x06, 0x01, 0x02])
    }

    func testEncodeScopeSettings() {
        XCTAssertEqual(CIVCodec.body(for: .setScopeSpan(halfSpanHz: 50_000)),
                       [0x27, 0x15, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setScopeRef(dB: -10.5)), [0x27, 0x19, 0x00, 0x01, 0x05, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setScopeRef(dB: 5)), [0x27, 0x19, 0x00, 0x00, 0x50, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setScopeMode(.fixed)), [0x27, 0x14, 0x00, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setScopeSpeed(.slow)), [0x27, 0x1A, 0x00, 0x02])
    }

    // MARK: Decoding (real replies from the radio)

    func testDecodeFrequencyReply() {
        // From the log: FE FE E0 A4 03 00 40 25 07 00 FD
        let f = frame([0xFE, 0xFE, 0xE0, 0xA4, 0x03, 0x00, 0x40, 0x25, 0x07, 0x00, 0xFD])
        guard case .frequency(let hz) = CIVCodec.decode(f) else { return XCTFail("not a frequency") }
        XCTAssertEqual(hz, 7_254_000)
    }

    func testDecodeModeReply() {
        // From the log: FE FE E0 A4 04 00 02 FD  (LSB, filter 2)
        let f = frame([0xFE, 0xFE, 0xE0, 0xA4, 0x04, 0x00, 0x02, 0xFD])
        guard case .mode(let mode, let filter) = CIVCodec.decode(f) else { return XCTFail("not a mode") }
        XCTAssertEqual(mode, .lsb)
        XCTAssertEqual(filter, 2)
    }

    func testDecodeLevelMeterAndTransmit() {
        guard case .level(let level, let value) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x14, 0x02, 0x01, 0x28, 0xFD]))
        else { return XCTFail("not a level") }
        XCTAssertEqual(level, .rfGain)
        XCTAssertEqual(value, 128)

        guard case .meter(let meter, let raw) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x15, 0x02, 0x01, 0x20, 0xFD]))
        else { return XCTFail("not a meter") }
        XCTAssertEqual(meter, .s)
        XCTAssertEqual(raw, 120)

        guard case .transmitting(let on) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x1C, 0x00, 0x01, 0xFD]))
        else { return XCTFail("not transmit state") }
        XCTAssertTrue(on)
    }

    func testDecodeScopeSettings() {
        guard case .scopeRef(let dB) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x27, 0x19, 0x00, 0x01, 0x05, 0x01, 0xFD]))
        else { return XCTFail("not scope ref") }
        XCTAssertEqual(dB, -10.5, accuracy: 0.001)

        guard case .scopeSpan(let span) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x27, 0x15, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00, 0xFD]))
        else { return XCTFail("not scope span") }
        XCTAssertEqual(span, 50_000)
    }

    func testDecodeAcknowledgements() {
        guard case .ok = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0xFB, 0xFD])) else { return XCTFail("not OK") }
        XCTAssertTrue(CIVCodec.isReply(frame([0xFE, 0xFE, 0xE0, 0xA4, 0xFB, 0xFD]), to: .setTransmit(true)))
        XCTAssertTrue(CIVCodec.isReply(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x03, 0x00, 0x40, 0x25, 0x07, 0x00, 0xFD]),
                                       to: .readFrequency))
        XCTAssertFalse(CIVCodec.isReply(frame([0xFE, 0xFE, 0xE0, 0xA4, 0xFB, 0xFD]), to: .readFrequency))
    }

    // MARK: Scope sweeps

    func testScopeSweepOverNetwork() {
        // Header from the log (fixed mode, 7.000-7.300 MHz) followed by three pixels.
        let bytes: [UInt8] = [0xFE, 0xFE, 0xE0, 0xA4, 0x27, 0x00, 0x00, 0x01, 0x01,
                              0x01, 0x00, 0x00, 0x00, 0x07, 0x00, 0x00, 0x00, 0x30, 0x07, 0x00, 0x00,
                              10, 20, 30, 0xFD]
        guard case .scopeWave(let part) = CIVCodec.decode(frame(bytes)) else { return XCTFail("not scope data") }
        XCTAssertEqual(part.part, 1)
        XCTAssertEqual(part.parts, 1)
        XCTAssertEqual(part.header?.mode, .fixed)
        XCTAssertEqual(part.header?.lowerEdgeHz, 7_000_000)
        XCTAssertEqual(part.header?.upperEdgeHz, 7_300_000)

        let sweep = ScopeAssembler().add(part)
        XCTAssertEqual(sweep?.pixels, [10, 20, 30])
    }

    // MARK: Receiver DSP, CW, VFOs, memories, band stacking and GPS (IC-705 CI-V Reference Guide)

    func testDSPAndNotchCommands() {
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.pbtInner, value: 128)), [0x14, 0x07, 0x01, 0x28])
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.pbtOuter, value: 100)), [0x14, 0x08, 0x01, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.notchPosition, value: 255)), [0x14, 0x0D, 0x02, 0x55])
        XCTAssertEqual(CIVCodec.body(for: .readLevel(.nrLevel)), [0x14, 0x06])
        XCTAssertEqual(CIVCodec.body(for: .readLevel(.nbLevel)), [0x14, 0x12])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.autoNotch, value: 1)), [0x16, 0x41, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.manualNotch, value: 0)), [0x16, 0x48, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.notchWidth, value: NotchWidth.narrow.rawValue)),
                       [0x16, 0x57, 0x02])
        guard case .level(let level, let value) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x14, 0x0D, 0x01, 0x40, 0xFD])) else {
            return XCTFail("expected a level")
        }
        XCTAssertEqual(level, .notchPosition)
        XCTAssertEqual(value, 140)
        guard case .function(let function, let raw) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x16, 0x57, 0x01, 0xFD])) else {
            return XCTFail("expected a function")
        }
        XCTAssertEqual(function, .notchWidth)
        XCTAssertEqual(NotchWidth(rawValue: raw), .mid)
    }

    func testCWCommands() {
        XCTAssertEqual(CIVCodec.body(for: .sendCW("CQ de ^AR")),
                       [0x17, 0x43, 0x51, 0x20, 0x64, 0x65, 0x20, 0x5E, 0x41, 0x52])
        XCTAssertEqual(CIVCodec.body(for: .stopCW), [0x17, 0xFF])
        XCTAssertEqual(CWText.chunks("CQ #1!"), ["CQ 1"], "characters the radio refuses are dropped")
        let long = String(repeating: "TEST ", count: 13)               // 65 characters
        XCTAssertEqual(CWText.chunks(long).map(\.count), [30, 30, 5])
        XCTAssertEqual(CWText.chunks(""), [])
        XCTAssertFalse(RadioCommand.sendCW("CQ").isSameKind(as: .sendCW("CQ")), "each piece is sent")
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.keySpeed, value: 85)), [0x14, 0x0C, 0x00, 0x85])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.breakIn, value: BreakIn.semi.rawValue)), [0x16, 0x47, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .readLevel(.cwPitch)), [0x14, 0x09])
        // Scales from the guide: 0000 = 6 WPM, 0255 = 48 WPM; 300 / 600 / 900 Hz; COMP 0 ... 10.
        XCTAssertEqual(Level.wordsPerMinute(0), 6)
        XCTAssertEqual(Level.wordsPerMinute(255), 48)
        XCTAssertEqual(Level.keySpeedValue(wordsPerMinute: 20), 85)
        XCTAssertEqual(Level.wordsPerMinute(85), 20)
        XCTAssertEqual(Level.cwPitchHz(0), 300)
        XCTAssertEqual(Level.cwPitchHz(128), 600)
        XCTAssertEqual(Level.cwPitchHz(255), 900)
        XCTAssertEqual(Level.compressorStep(255), 10)
        XCTAssertEqual(Level.compressorStep(128), 5)
    }

    func testTransmitAudioAndSupplyCommands() {
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.compressor, value: 1)), [0x16, 0x44, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.monitor, value: 1)), [0x16, 0x45, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setFunction(.vox, value: 0)), [0x16, 0x46, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .setLevel(.compressorLevel, value: 128)), [0x14, 0x0E, 0x01, 0x28])
        XCTAssertEqual(CIVCodec.body(for: .readLevel(.monitorLevel)), [0x14, 0x15])
        XCTAssertEqual(CIVCodec.body(for: .readLevel(.voxGain)), [0x14, 0x16])
        XCTAssertEqual(CIVCodec.body(for: .readMeter(.supplyVoltage)), [0x15, 0x15])
        XCTAssertEqual(CIVCodec.body(for: .readMeter(.supplyCurrent)), [0x15, 0x16])
        guard case .meter(let meter, let raw) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x15, 0x15, 0x02, 0x41, 0xFD])) else {
            return XCTFail("expected a meter")
        }
        XCTAssertEqual(meter, .supplyVoltage)
        XCTAssertEqual(RigProfile.ic705.supplyVoltageScale?.value(forRaw: raw) ?? 0, 16, accuracy: 0.01)
        XCTAssertEqual(RigProfile.ic705.supplyCurrentScale?.value(forRaw: 121) ?? 0, 2, accuracy: 0.01)
        XCTAssertNil(RigProfile.ic9700.supplyVoltageScale)
    }

    func testVFOAndSplitCommands() {
        XCTAssertEqual(CIVCodec.body(for: .selectVFO(.a)), [0x07, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .selectVFO(.b)), [0x07, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .equalizeVFOs), [0x07, 0xA0])
        XCTAssertEqual(CIVCodec.body(for: .exchangeVFOs), [0x07, 0xB0])
        XCTAssertEqual(CIVCodec.body(for: .setDuplex(.splitOn)), [0x0F, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setDuplex(.splitOff)), [0x0F, 0x00])
        XCTAssertEqual(CIVCodec.body(for: .readUnselectedVFOFrequency), [0x25, 0x01])
        XCTAssertEqual(CIVCodec.body(for: .setUnselectedVFOFrequency(hz: 14_205_000)),
                       [0x25, 0x01, 0x00, 0x50, 0x20, 0x14, 0x00])
        guard case .unselectedVFOFrequency(let hz) =
                CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x25, 0x01, 0x00, 0x50, 0x20, 0x14, 0x00, 0xFD])) else {
            return XCTFail("expected the other VFO's frequency")
        }
        XCTAssertEqual(hz, 14_205_000)
        guard case .duplex(let duplex) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x0F, 0x01, 0xFD])) else {
            return XCTFail("expected split")
        }
        XCTAssertEqual(duplex, .splitOn)
    }

    /// 1A 00 contents: group, channel, select/split, frequency, mode, filter, data, tone/duplex,
    /// DSQL, two tones, DTCS, DV code, offset, UR / R1 / R2 and the name: 68 bytes.
    private func memoryContents(channel: UInt8, name: String) -> [UInt8] {
        var d: [UInt8] = [0x00, 0x00, 0x00, channel, 0x00]
        d += [0x00, 0x00, 0x85, 0x46, 0x01]                     // 146.850 000 MHz
        d += [0x05, 0x01, 0x00, 0x01, 0x00]                     // FM, FIL1, no DATA, tone, DSQL
        d += [0x00, 0x08, 0x85, 0x00, 0x08, 0x85, 0x00, 0x00, 0x23, 0x00]   // tones, DTCS, DV code
        d += [0x00, 0x60, 0x00]                                 // offset 0.6 MHz
        d += Array(repeating: 0x20, count: 24)                  // UR, R1, R2
        d += Array(name.utf8) + Array(repeating: 0x20, count: 16 - name.utf8.count)
        return d
    }

    func testMemoryCommands() {
        XCTAssertEqual(CIVCodec.body(for: .selectMemoryGroup(3)), [0x08, 0xA0, 0x00, 0x03])
        XCTAssertEqual(CIVCodec.body(for: .selectMemoryChannel(12)), [0x08, 0x00, 0x12])
        XCTAssertEqual(CIVCodec.body(for: .vfoMode), [0x07])
        XCTAssertEqual(CIVCodec.body(for: .writeMemory), [0x09])
        XCTAssertEqual(CIVCodec.body(for: .readMemory(group: 0, channel: 12)), [0x1A, 0x00, 0x00, 0x00, 0x00, 0x12])
        XCTAssertEqual(RadioCommand.readMemory(group: 0, channel: 12).reply,
                       .data(code: [0x1A, 0x00, 0x00, 0x00, 0x00, 0x12]))
        XCTAssertFalse(RadioCommand.selectMemoryChannel(1).isSameKind(as: .selectMemoryChannel(2)))

        let contents = memoryContents(channel: 0x12, name: "RPT VK2RMP")
        XCTAssertEqual(contents.count, 68)
        guard case .memory(let memory) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x1A, 0x00] + contents + [0xFD])) else {
            return XCTFail("expected a memory channel")
        }
        XCTAssertEqual(memory.channel, 12)
        XCTAssertEqual(memory.frequencyHz, 146_850_000)
        XCTAssertEqual(memory.mode, .fm)
        XCTAssertEqual(memory.name, "RPT VK2RMP")
        // An empty channel: FF after the channel number.
        guard case .memory(let empty) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x1A, 0x00, 0x00, 0x00, 0x00, 0x40, 0xFF, 0xFD])) else {
            return XCTFail("expected an empty memory channel")
        }
        XCTAssertEqual(empty.channel, 40)
        XCTAssertTrue(empty.isEmpty)
    }

    func testBandStackCommands() {
        XCTAssertEqual(CIVCodec.body(for: .readBandStack(bandCode: 0x05, register: 1)), [0x1A, 0x01, 0x05, 0x01])
        XCTAssertEqual(RigProfile.ic705.bandStackCodes["20m"], 0x05)
        XCTAssertEqual(RigProfile.ic705.bandStackCodes["6m"], 0x10)
        XCTAssertEqual(RigProfile.ic705.bandStackCodes["70cm"], 0x14)
        let body: [UInt8] = [0x1A, 0x01, 0x05, 0x02, 0x00, 0x40, 0x07, 0x14, 0x00, 0x01, 0x01, 0x01, 0x00, 0x00]
        guard case .bandStack(let entry) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4] + body + [0xFD])) else {
            return XCTFail("expected a band stacking register")
        }
        XCTAssertEqual(entry, BandStackEntry(bandCode: 0x05, register: 2, frequencyHz: 14_074_000,
                                             mode: .usb, filter: 1, dataMode: true))
    }

    /// 23 00, laid out as the guide's manual position entry (see CIVCodec.decodePosition):
    /// 33°52.110' S, 151°12.540' E, 42.5 m, 270°, 12.3 km/h, 2026-12-15 10:20:30 UTC.
    func testPositionDecode() throws {
        XCTAssertEqual(CIVCodec.body(for: .readPosition), [0x23, 0x00])
        let d: [UInt8] = [0x33, 0x52, 0x11, 0x00, 0x00,                // latitude, south
                          0x01, 0x51, 0x12, 0x54, 0x00, 0x01,          // longitude, east
                          0x00, 0x04, 0x25, 0x00,                      // altitude 0042.5 m, +
                          0x02, 0x70,                                  // course
                          0x00, 0x01, 0x23,                            // speed
                          0x20, 0x26, 0x12, 0x15, 0x10, 0x20, 0x30]    // date and time
        guard case .position(let decoded) = CIVCodec.decode(frame([0xFE, 0xFE, 0xE0, 0xA4, 0x23, 0x00] + d + [0xFD])) else {
            return XCTFail("expected a position")
        }
        let p = try XCTUnwrap(decoded)
        XCTAssertEqual(p.latitude, -(33 + 52.110 / 60), accuracy: 1e-9)
        XCTAssertEqual(p.longitude, 151 + 12.540 / 60, accuracy: 1e-9)
        XCTAssertEqual(p.altitudeMetres ?? 0, 42.5, accuracy: 1e-9)
        XCTAssertEqual(p.courseDegrees, 270)
        XCTAssertEqual(p.speedKmh ?? 0, 12.3, accuracy: 1e-9)
        XCTAssertEqual(p.time, Date(timeIntervalSince1970: 1_797_330_030))
        // No fix: digits that are not BCD.
        XCTAssertNil(CIVCodec.decodePosition(Array(repeating: 0xFF, count: 27)))
        // A radio with no fix answers NG, which ends the wait for the reply.
        XCTAssertTrue(CIVCodec.isReply(frame([0xFE, 0xFE, 0xE0, 0xA4, 0xFA, 0xFD]), to: .readPosition))
        XCTAssertFalse(CIVCodec.isReply(frame([0xFE, 0xFE, 0xE0, 0xA4, 0xFA, 0xFD]), to: .readFrequency))
    }

    // MARK: Frame reassembly

    func testFramesSplitAcrossChunks() {
        let parser = CIVFrameParser()
        XCTAssertTrue(parser.feed([0xFE, 0xFE, 0xE0]).isEmpty)
        XCTAssertTrue(parser.feed([0xA4, 0x03, 0x00, 0x40]).isEmpty)
        let frames = parser.feed([0x25, 0x07, 0x00, 0xFD, 0xFE, 0xFE, 0xE0, 0xA4, 0xFB, 0xFD])
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames.first?.body.first, 0x03)
        XCTAssertEqual(frames.last?.body, [0xFB])
    }

    func testGarbageIsIgnored() {
        let frames = CIVFrameParser().feed([0x12, 0x34, 0xFE, 0xFE, 0xE0, 0xA4, 0xFB, 0xFD, 0x99])
        XCTAssertEqual(frames.count, 1)
    }
}
