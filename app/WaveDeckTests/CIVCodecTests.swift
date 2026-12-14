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
