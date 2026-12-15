// Tests for the packet layer: FCS, HDLC, AX.25, the AFSK modem (signals made by the
// modulator, with noise and FM twist added, and one packet recorded from the IC-705), and
// APRS decoding. Expected values for the
// compressed position come from the APRS 1.0.1 specification.

import XCTest
@testable import WaveDeck

final class PacketTests: XCTestCase {

    private func frame(_ info: String, source: String = "VK2APL-9", destination: String = "APRS",
                       path: [String] = ["WIDE1-1", "WIDE2-1"]) -> AX25Frame {
        AX25Frame(destination: AX25Address(destination)!, source: AX25Address(source)!,
                  path: path.map { AX25Address($0)! }, info: Array(info.utf8))
    }

    /// Repeatable noise, so the tests never flicker.
    private struct Noise {
        var state: UInt64 = 12345
        mutating func next() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float(Int64(bitPattern: state >> 11) % 2001 - 1000) / 1000     // -1...1
        }
    }

    private func decode(_ audio: [Float], sampleRate: Double) -> [AX25Frame] {
        var receiver = PacketReceiver(sampleRate: sampleRate)
        var frames: [AX25Frame] = []
        var i = 0
        while i < audio.count {                          // in blocks, as from the radio
            let block = Array(audio[i..<min(i + 160, audio.count)])
            frames += receiver.process(block)
            i += 160
        }
        return frames
    }

    // MARK: Framing

    func testFCSCheckValue() {
        XCTAssertEqual(FrameCheck.fcs(Array("123456789".utf8)), 0x906E, "CRC-16/X-25 check value")
        let body: [UInt8] = [1, 2, 3, 250]
        XCTAssertEqual(FrameCheck.verified(FrameCheck.appending(to: body)), body)
        XCTAssertNil(FrameCheck.verified(FrameCheck.appending(to: body).map { $0 ^ 0x01 }))
    }

    func testAX25RoundTripAndMonitorText() {
        var f = frame("!3351.20S/15112.40E>")
        f.path[0].repeated = true
        let parsed = AX25Frame(bytes: f.bytes)
        XCTAssertEqual(parsed, f)
        XCTAssertEqual(parsed?.monitorText, "VK2APL-9>APRS,WIDE1-1*,WIDE2-1:!3351.20S/15112.40E>")
        XCTAssertTrue(parsed?.isUI ?? false)
        XCTAssertNil(AX25Frame(bytes: [0x82, 0xA0]), "too short")
    }

    func testHDLCRoundTripWithBitStuffing() {
        // 0xFF bytes force a stuffed 0 after every five 1s.
        let bytes = frame("\u{7F}\u{7F}~~ stuffing").bytes + [0xFF, 0xFF, 0x7E]
        var decoder = HDLCDecoder()
        var out: [[UInt8]] = []
        for bit in HDLCEncoder.bits(for: bytes, leadingFlags: 3, trailingFlags: 2) {
            if let frame = decoder.process(bit) { out.append(frame) }
        }
        XCTAssertEqual(out, [bytes])
    }

    /// The tones a slicer would hold for a frame: after the opening flag, to the closing flag.
    private func tones(for bytes: [UInt8], previous: Bool = true) -> [Bool] {
        var tone = previous
        return HDLCEncoder.bits(for: bytes, leadingFlags: 0, trailingFlags: 1).map { bit in
            if !bit { tone.toggle() }                       // NRZI: a 0 is a change of tone
            return tone
        }
    }

    func testFrameRepairInvertsTheLeastReliableTones() {
        let bytes = frame("!3351.20S/15112.40E>repair test").bytes
        let good = tones(for: bytes)
        for wrong in [[40], [40, 101], [57, 58]] {           // one tone, two tones, two adjacent
            var t = good
            var m = good.map { _ in Float(1) }
            for (k, i) in wrong.enumerated() { t[i].toggle(); m[i] = 0.1 + 0.05 * Float(k) }
            XCTAssertEqual(FrameRepair.repair(tones: t, margins: m, previous: true), bytes, "wrong tones \(wrong)")
        }
        // Three wrong tones are beyond it.
        var t = good
        var m = good.map { _ in Float(1) }
        for i in [30, 70, 110] { t[i].toggle(); m[i] = 0.1 }
        XCTAssertNil(FrameRepair.repair(tones: t, margins: m, previous: true))
        // A wrong tone that is not among the least reliable is not found.
        t = good
        m = good.map { _ in Float(1) }
        t[40].toggle()
        for i in 60..<80 { m[i] = 0.1 }
        XCTAssertNil(FrameRepair.repair(tones: t, margins: m, previous: true))
    }

    func testFrameRepairAcceptsOnlyAPRSFrames() {
        XCTAssertTrue(FrameRepair.isPlausible(frame("!3351.20S/15112.40E>").bytes))
        var connected = frame("text")
        connected.control = 0x10                            // an I frame, not UI
        XCTAssertFalse(FrameRepair.isPlausible(connected.bytes))
        var lowercase = frame("text").bytes
        lowercase[0] = UInt8(ascii: "a") << 1               // not a call sign character
        XCTAssertFalse(FrameRepair.isPlausible(lowercase))
        // Random tones are never turned into a frame.
        var noise = Noise()
        for _ in 0..<50 {
            let t = (0..<400).map { _ in noise.next() > 0 }
            let m = (0..<400).map { _ in abs(noise.next()) }
            XCTAssertNil(FrameRepair.repair(tones: t, margins: m, previous: true))
        }
    }

    // MARK: Modem

    func testDecodeGeneratedAudioAtRadioRates() {
        let f = frame("!3351.20S/15112.40E>088/036 test")
        for rate in [8_000.0, 16_000, 44_100] {
            let audio = [Float](repeating: 0, count: 500)
                + AFSKModulator.audio(for: f.bytes, sampleRate: rate)
                + [Float](repeating: 0, count: 500)
            XCTAssertEqual(decode(audio, sampleRate: rate), [f], "at \(rate) Hz")
        }
    }

    func testDecodeWithNoiseTwistAndTwoFrames() {
        let rate = 8_000.0
        let first = frame("`I(Ql!>/]\"4W}first", destination: "S32UVT")
        let second = frame(">second frame")
        var audio = AFSKModulator.audio(for: first.bytes, sampleRate: rate)
            + [Float](repeating: 0, count: 2000)
            + AFSKModulator.audio(for: second.bytes, sampleRate: rate)
        // FM de-emphasis twist: a strong first-order low-pass, so 2200 Hz is much weaker.
        let a = Float(exp(-1 / (rate * 300e-6)))
        var y: Float = 0
        for i in audio.indices {
            y = a * y + (1 - a) * audio[i]
            audio[i] = y
        }
        // Noise about 15 dB below the signal.
        var noise = Noise()
        let rms = (audio.reduce(0) { $0 + $1 * $1 } / Float(audio.count)).squareRoot()
        for i in audio.indices { audio[i] += 0.3 * rms * noise.next() }
        XCTAssertEqual(decode(audio, sampleRate: rate), [first, second])
    }

    /// A real packet, recorded from an IC-705 over the network at 8 kHz (VK2RAG-1 at
    /// Somersby, via VK2AMW-3). With a one-bit correlator window it failed to decode.
    func testDecodeRecordedPacketFromIC705() throws {
        let url = try XCTUnwrap(Bundle(for: PacketTests.self).url(forResource: "aprs-ic705-vk2rag",
                                                                 withExtension: "wav"))
        let audio = try WAVFile.read(url)
        XCTAssertEqual(audio.sampleRate, 8_000)
        let frames = decode(audio.samples, sampleRate: audio.sampleRate)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames.first?.source.text, "VK2RAG-1")
        XCTAssertEqual(frames.first.map { String(decoding: $0.info, as: UTF8.self) },
                       "!3321.67SS15117.46E#PHG4650/W2 Digi   Somersby")
    }

    /// Two weak packets from a distant digipeater (VK2RHR-1, Southern Highlands), recorded from
    /// the IC-705 at 8 kHz. Only the band-pass decoder in PacketReceiver gets them.
    func testDecodeWeakRecordedPackets() throws {
        let url = try XCTUnwrap(Bundle(for: PacketTests.self).url(forResource: "aprs-ic705-vk2rhr-weak",
                                                                 withExtension: "wav"))
        let audio = try WAVFile.read(url)
        let frames = decode(audio.samples, sampleRate: audio.sampleRate)
        XCTAssertEqual(frames.map(\.source.text), ["VK2RHR-1", "VK2RHR-1"])
        XCTAssertEqual(frames.map { String(decoding: $0.info, as: UTF8.self) }, [
            "@090818z3422.24SI15020.13E#Southern Highlands W1 Digi  U=14.0V,T=41.0C",
            ";146.825  *090819z3422.24S/15020.13ErT091 -060 2mRPT",
        ])
    }

    /// A weak telemetry packet (VK2RHR-1 via VK2AMW-3) with the space tone 5 dB below the mark,
    /// under open-squelch noise, recorded from the IC-705 at 8 kHz. Neither path decodes it with
    /// equal tone weights; the slicers at +1.5 to +4.5 dB do.
    func testDecodeTwistedRecordedPacket() throws {
        let url = try XCTUnwrap(Bundle(for: PacketTests.self).url(forResource: "aprs-ic705-vk2rhr-twist",
                                                                 withExtension: "wav"))
        let audio = try WAVFile.read(url)
        let frames = decode(audio.samples, sampleRate: audio.sampleRate)
        XCTAssertEqual(frames.map(\.source.text), ["VK2RHR-1"])
        XCTAssertEqual(frames.map { String(decoding: $0.info, as: UTF8.self) },
                       ["T#131,187,003,000,100,000,00000000"])
    }

    /// The three recordings, doubled to 16 kHz (the default audio rate) by linear interpolation,
    /// decode as they do at 8 kHz.
    func testDecodeRecordingsAt16kHz() throws {
        let expected = ["aprs-ic705-vk2rag": 1, "aprs-ic705-vk2rhr-weak": 2, "aprs-ic705-vk2rhr-twist": 1]
        for (name, count) in expected {
            let url = try XCTUnwrap(Bundle(for: PacketTests.self).url(forResource: name, withExtension: "wav"))
            let audio = try WAVFile.read(url)
            var doubled: [Float] = []
            doubled.reserveCapacity(audio.samples.count * 2)
            for (i, s) in audio.samples.enumerated() {
                let next = i + 1 < audio.samples.count ? audio.samples[i + 1] : s
                doubled += [s, (s + next) / 2]
            }
            XCTAssertEqual(decode(doubled, sampleRate: audio.sampleRate * 2).count, count, name)
        }
    }

    func testSlicerGainsIncludeUnity() {
        XCTAssertTrue(PacketReceiver.slicerGainsDB.contains(0))     // busy detection uses it
        XCTAssertEqual(PacketReceiver.slicerGainsDB, PacketReceiver.slicerGainsDB.sorted())
    }

    func testNoFramesFromNoise() {
        var noise = Noise()
        let audio = (0..<80_000).map { _ in 0.3 * noise.next() }
        XCTAssertTrue(decode(audio, sampleRate: 8_000).isEmpty)
    }

    // MARK: APRS

    private func report(_ info: String, destination: String = "APRS") -> APRSPacket {
        APRSReport(source: "VK2APL-9", destination: destination, info: Array(info.utf8)).packet
    }

    func testUncompressedPositionWithCourseAndSpeed() {
        guard case .position(let p) = report("!3351.20S/15112.40E>088/036 mobile") else { return XCTFail() }
        XCTAssertEqual(p.latitude, -(33 + 51.20 / 60), accuracy: 1e-6)
        XCTAssertEqual(p.longitude, 151 + 12.40 / 60, accuracy: 1e-6)
        XCTAssertEqual(p.symbolTable, "/")
        XCTAssertEqual(p.symbolCode, ">")
        XCTAssertEqual(p.courseDegrees, 88)
        XCTAssertEqual(p.speedKnots, 36)
        XCTAssertEqual(p.comment, "mobile")
    }

    func testPositionWithTimestampAndAmbiguity() {
        guard case .position(let p) = report("@092345z3351.  S/15112.  E-Home") else { return XCTFail() }
        XCTAssertEqual(p.latitude, -(33 + 51.0 / 60), accuracy: 1e-6)
        XCTAssertEqual(p.longitude, 151 + 12.0 / 60, accuracy: 1e-6)
        XCTAssertEqual(p.comment, "Home")
    }

    func testCompressedPosition() {
        // APRS 1.0.1 chapter 9 example: 49 30' N, 72 45' W, course 88, speed 36.2 knots.
        guard case .position(let p) = report("!/5L!!<*e7>7P[") else { return XCTFail() }
        XCTAssertEqual(p.latitude, 49.5, accuracy: 1e-4)
        XCTAssertEqual(p.longitude, -72.75, accuracy: 1e-4)
        XCTAssertEqual(p.courseDegrees, 88)
        XCTAssertEqual(p.speedKnots ?? 0, 36.2, accuracy: 0.1)
    }

    func testMicE() {
        // Destination S32UVT: 33 25.64 N, longitude offset +100, west.
        guard case .position(let p) = report("`(_fn\"Oj/", destination: "S32UVT") else { return XCTFail() }
        XCTAssertEqual(p.latitude, 33 + 25.64 / 60, accuracy: 1e-6)
        XCTAssertEqual(p.longitude, -(112 + 7.74 / 60), accuracy: 1e-6)
        XCTAssertEqual(p.speedKnots, 20)
        XCTAssertEqual(p.courseDegrees, 251)
        XCTAssertEqual(p.symbolTable, "/")
        XCTAssertEqual(p.symbolCode, "j")
    }

    func testObjectItemMessageStatus() {
        guard case .object(let name, let alive, let p) = report(";LEADER   *092345z4903.50N/07201.75W>088/036") else {
            return XCTFail()
        }
        XCTAssertEqual(name, "LEADER")
        XCTAssertTrue(alive)
        XCTAssertEqual(p.latitude, 49 + 3.5 / 60, accuracy: 1e-6)

        guard case .item(let itemName, _, _) = report(")AID #2!4903.50N/07201.75WA") else { return XCTFail() }
        XCTAssertEqual(itemName, "AID #2")

        XCTAssertEqual(report(":VK2XYZ   :Hello there{42"),
                       .message(addressee: "VK2XYZ", text: "Hello there", id: "42"))
        XCTAssertEqual(report(">Net tonight"), .status("Net tonight"))
        XCTAssertEqual(report("random text"), .other("random text"))
    }

    func testThirdPartyTrafficReportsOriginalSender() {
        let r = APRSReport(source: "VK2RGW", destination: "APRS",
                           info: Array("}VK2XYZ-7>APRS,TCPIP,VK2RGW*:!3351.20S/15112.40E-".utf8))
        XCTAssertEqual(r.source, "VK2XYZ-7")
        XCTAssertNotNil(r.packet.position)
    }

    // MARK: Recordings

    func testWAVWriteAndRead() throws {
        let samples: [Float] = [0, 0.5, -0.5, 0.25]
        var data = WAVFile.header(sampleRate: 8000, dataBytes: samples.count * 2)
        data.append(WAVFile.pcm16(samples))
        let audio = try WAVFile.read(data)
        XCTAssertEqual(audio.sampleRate, 8000)
        XCTAssertEqual(audio.samples.count, 4)
        for (a, b) in zip(samples, audio.samples) { XCTAssertEqual(a, b, accuracy: 1.0 / 16384) }
    }

    // MARK: Sending

    func testAPRSEncoderRoundTrip() {
        XCTAssertEqual(APRSEncoder.coordinate(-(33 + 51.20 / 60), degreeDigits: 2, positive: "N", negative: "S"), "3351.20S")
        XCTAssertEqual(APRSEncoder.coordinate(151 + 12.40 / 60, degreeDigits: 3, positive: "E", negative: "W"), "15112.40E")
        XCTAssertEqual(APRSEncoder.coordinate(10.999999, degreeDigits: 2, positive: "N", negative: "S"), "1100.00N",
                       "59.9999 minutes rounds up to the next degree")
        let info = APRSEncoder.position(latitude: -33.8688, longitude: 151.2093, symbolTable: "/", symbolCode: "-",
                                        comment: "WaveDeck | test")
        XCTAssertEqual(info, "!3352.13S/15112.56E-WaveDeck  test")
        guard case .position(let p) = report(info) else { return XCTFail() }
        XCTAssertEqual(p.latitude, -33.8688, accuracy: 0.0001)
        XCTAssertEqual(p.longitude, 151.2093, accuracy: 0.0001)
        XCTAssertEqual(p.symbolCode, "-")
    }

    func testTXDelayFlags() {
        XCTAssertEqual(AFSKModulator.flags(forMilliseconds: 300), 45)      // 300 ms at 1200 baud, 8 bits a flag
        XCTAssertEqual(AFSKModulator.flags(forMilliseconds: 0), 1)
    }

    func testChannelBusyWhileAPacketIsHeard() {
        let rate = 8_000.0
        let audio = [Float](repeating: 0, count: 4000)
            + AFSKModulator.audio(for: frame(String(repeating: "x", count: 60)).bytes, sampleRate: rate, leadingFlags: 36)
        var receiver = PacketReceiver(sampleRate: rate)
        var busy: [Bool] = []
        var i = 0
        while i < audio.count {
            _ = receiver.process(Array(audio[i..<min(i + 160, audio.count)]))
            busy.append(receiver.channelBusy)
            i += 160
        }
        XCTAssertFalse(busy[..<25].contains(true), "silence: clear")
        let packetBlocks = busy[(25 + 8)..<(busy.count - 2)]       // from 64 ms into the flags
        XCTAssertFalse(packetBlocks.isEmpty)
        XCTAssertTrue(packetBlocks.allSatisfy { $0 }, "busy from the opening flags to the end of the frame")
    }

    func testBeaconSettingsValidation() {
        var settings = BeaconSettings()
        XCTAssertNil(settings.source, "no call sign yet")
        settings.callsign = " vk2apl-7 "
        XCTAssertEqual(settings.source, AX25Address(call: "VK2APL", ssid: 7))
        XCTAssertEqual(settings.pathAddresses?.map(\.text), ["WIDE1-1", "WIDE2-1"])
        settings.path = ""
        XCTAssertEqual(settings.pathAddresses?.count, 0, "an empty path is allowed")
        settings.path = "WIDE1-1,TOO-LONG-CALL"
        XCTAssertNil(settings.pathAddresses)
        settings.fixedLatitude = "-33.8688"
        settings.fixedLongitude = "151.2093"
        XCTAssertEqual(settings.fixedPosition?.latitude, -33.8688)
        settings.fixedLatitude = "95"
        XCTAssertNil(settings.fixedPosition)
    }

    func testBeaconInterval() throws {
        var settings = BeaconSettings()
        XCTAssertEqual(settings.beaconInterval, 1800, "30 minutes by default")
        settings.intervalSeconds = 30
        XCTAssertEqual(settings.beaconInterval, 30)
        settings.intervalSeconds = 5
        XCTAssertEqual(settings.beaconInterval, 30, "never below 30 s")
        XCTAssertEqual(BeaconSettings.intervals.first, 30)
        XCTAssertEqual(BeaconSettings.intervalText(30), "30 s")
        XCTAssertEqual(BeaconSettings.intervalText(120), "2 min")
        XCTAssertEqual(BeaconSettings.intervalText(3600), "1 h")
        // Settings saved by the earlier version (interval in minutes) still load.
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(BeaconSettings())) as? [String: Any] ?? [:]
        old["intervalMinutes"] = 20
        old["callsign"] = "VK2APL-7"
        let data = try JSONSerialization.data(withJSONObject: old)
        let loaded = try JSONDecoder().decode(BeaconSettings.self, from: data)
        XCTAssertEqual(loaded.callsign, "VK2APL-7")
        XCTAssertEqual(loaded.beaconInterval, 1800)
    }

    // MARK: Messages

    func testMessageEncodingAndAcknowledgements() {
        let info = APRSEncoder.message(to: "vk2xyz-9", text: "Hello | there", number: "12")
        XCTAssertEqual(info, ":VK2XYZ-9 :Hello  there{12")
        XCTAssertEqual(report(info), .message(addressee: "VK2XYZ-9", text: "Hello  there", id: "12"))
        XCTAssertEqual(APRSEncoder.ack(to: "VK2XYZ-9", number: "12"), ":VK2XYZ-9 :ack12")
        XCTAssertEqual(APRSParser.messageKind(text: "ack12", number: nil), .ack("12"))
        XCTAssertEqual(APRSParser.messageKind(text: "rej7", number: nil), .reject("7"))
        XCTAssertEqual(APRSParser.messageKind(text: "Acknowledged", number: nil), .text("Acknowledged", number: nil))
        XCTAssertEqual(report(":VK2APL-7 :Hi{3}AB"), .message(addressee: "VK2APL-7", text: "Hi", id: "3"),
                       "APRS 1.1 reply-ack: the number is before the }")
        XCTAssertTrue(APRSEncoder.position(latitude: 0, longitude: 0, symbolTable: "/", symbolCode: ">",
                                           comment: "", messaging: true).hasPrefix("="))
    }

    @MainActor
    func testMessageCenterAcknowledgesAndTracksDelivery() {
        let key = "test.aprsMessages"
        UserDefaults.standard.removeObject(forKey: key)
        let center = MessageCenter(storageKey: key)
        var sent: [String] = []
        center.ownCall = { AX25Address(call: "VK2APL", ssid: 7) }
        center.path = { [] }
        center.sendFrame = { sent.append($0.infoText) }

        center.received(from: "VK2XYZ-9", addressee: "VK2APL-7", text: "Hello", number: "12")
        XCTAssertEqual(sent, [":VK2XYZ-9 :ack12"], "a numbered message is acknowledged at once")
        center.received(from: "VK2XYZ-9", addressee: "VK2APL-7", text: "Hello", number: "12")
        XCTAssertEqual(sent.count, 2, "a repeat is acknowledged again")
        XCTAssertEqual(center.thread(with: "VK2XYZ-9").count, 1, "but shown once")
        XCTAssertEqual(center.unreadTotal, 1)
        center.received(from: "VK2XYZ-9", addressee: "VK2ABC", text: "Not ours", number: "13")
        XCTAssertEqual(sent.count, 2, "messages to other stations are left alone")

        XCTAssertNil(center.send("Hi back", to: "vk2xyz-9"))
        let outgoing = sent.last ?? ""
        XCTAssertTrue(outgoing.hasPrefix(":VK2XYZ-9 :Hi back{"))
        let number = String(outgoing.split(separator: "{").last ?? "")
        XCTAssertEqual(center.thread(with: "VK2XYZ-9").last?.status, .sending)
        center.received(from: "VK2XYZ-9", addressee: "VK2APL-7", text: "ack" + number, number: nil)
        XCTAssertEqual(center.thread(with: "VK2XYZ-9").last?.status, .acknowledged)
        center.markRead("VK2XYZ-9")
        XCTAssertEqual(center.unreadTotal, 0)
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: key + ".nextNumber")
    }
}
