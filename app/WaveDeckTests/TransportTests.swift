// Tests for the transport layer's pure parts: password encoding, packet builders
// and parsers. Some packets are taken from real IC-705 console logs.

import XCTest
@testable import WaveDeck

final class TransportTests: XCTestCase {

    private let ids = IcomPacket.StreamIDs(mine: 0x11223344, remote: 0x55667788)

    private func hex(_ text: String, size: Int) -> [UInt8] {
        var bytes = text.split(separator: " ").compactMap { UInt8($0, radix: 16) }
        if bytes.count < size { bytes += [UInt8](repeating: 0, count: size - bytes.count) }
        return bytes
    }

    // MARK: Password encoding (same table as wfview)

    func testPasscode() {
        XCTAssertEqual(IcomPasscode.encode("a"), [0x38])
        XCTAssertEqual(IcomPasscode.encode("abc"), [0x38, 0x2E, 0x40])
        XCTAssertEqual(IcomPasscode.encode("~~"), [0x52, 0x47], "wrap-around above 126")
        XCTAssertEqual(IcomPasscode.encode("Test1234"), [0x6B, 0x3F, 0x5C, 0x31, 0x7E, 0x65, 0x49, 0x72])
        XCTAssertEqual(IcomPasscode.encode(String(repeating: "x", count: 20)).count, 16, "max 16 characters")
    }

    // MARK: Builders

    func testLoginPacketLayout() {
        let header = IcomPacket.InnerHeader(requestType: IcomPacket.Request.login, innerSeq: 0x30,
                                            tokRequest: 0xABCD, token: 0)
        let b = IcomPacket.login(header: header, ids: ids, username: "abc", password: "a", clientName: "iPad")
        XCTAssertEqual(b.count, 0x80)
        XCTAssertEqual(b.le32(0x00), 0x80)
        XCTAssertEqual(b.le32(0x08), ids.mine)
        XCTAssertEqual(b.le32(0x0C), ids.remote)
        XCTAssertEqual(Array(b[0x10..<0x14]), [0x00, 0x00, 0x00, 0x70], "payload size, big-endian")
        XCTAssertEqual(b[0x14], 0x01)
        XCTAssertEqual(b.be16(0x16), 0x30, "inner sequence starts at 0x30 like wfview")
        XCTAssertEqual(b.le16(0x1A), 0xABCD)
        XCTAssertEqual(Array(b[0x40..<0x43]), [0x38, 0x2E, 0x40])
        XCTAssertEqual(b.cString(0x60, length: 16), "iPad")
    }

    func testCIVDataPacket() {
        let civ: [UInt8] = [0xFE, 0xFE, 0xA4, 0xE0, 0x03, 0xFD]
        let b = IcomPacket.civData(civ, civSeq: 0x0102, ids: ids)
        XCTAssertEqual(b.count, 0x15 + civ.count)
        XCTAssertEqual(b[0x10], 0xC1)
        XCTAssertEqual(b.le16(0x11), UInt16(civ.count))
        XCTAssertEqual(b.be16(0x13), 0x0102)
        XCTAssertEqual(IcomPacket.civPayload(b), civ)
    }

    func testTransmitAudioPacket() {
        let samples = [UInt8](repeating: 0x11, count: 320)
        let b = IcomPacket.audioData(samples, audioSeq: 7, ids: ids)
        XCTAssertEqual(b.count, 0x18 + 320)
        XCTAssertEqual(b.le16(0x10), 0x0080, "ident")
        XCTAssertEqual(b.be16(0x12), 7, "audio sequence, big-endian")
        XCTAssertEqual(b.be16(0x16), 320, "data length, big-endian")
    }

    func testOpenClosePacket() {
        let b = IcomPacket.openClose(open: true, civSeq: 3, ids: ids)
        XCTAssertEqual(b.count, 0x16)
        XCTAssertEqual(Array(b[0x10...0x11]), [0xC0, 0x01])
        XCTAssertEqual(b[0x15], 0x04)
    }

    // MARK: Parsers (real packets from the log)

    func testLoginReplyAccepted() {
        let b = hex("60 00 00 00 00 00 01 00 CB 0B 98 EC DD 60 11 A8 00 00 00 50 02 00 00 30 00 00 0A 17 58 CE 21 78", size: 0x60)
        let reply = IcomPacket.LoginReply(b)
        XCTAssertNotNil(reply)
        XCTAssertEqual(reply?.tokRequest, 0x170A)
        XCTAssertEqual(reply?.token, 0x7821CE58)
        XCTAssertEqual(reply?.credentialsRejected, false)
    }

    func testLoginReplyRejected() {
        var b = hex("60 00 00 00 00 00 02 00 21 F9 7E AA FE D4 84 2F 00 00 00 50 02 00 00 30 00 00 06 4D", size: 0x60)
        b.replaceSubrange(0x30..<0x34, with: [0xFF, 0xFF, 0xFF, 0xFE])
        XCTAssertEqual(IcomPacket.LoginReply(b)?.credentialsRejected, true)
    }

    func testStreamStatusPorts() {
        var b = [UInt8](repeating: 0, count: 0x50)
        b.putBE16(50002, at: 0x42)
        b.putBE16(50003, at: 0x46)
        let status = IcomPacket.StreamStatus(b)
        XCTAssertEqual(status?.civPort, 50002)
        XCTAssertEqual(status?.audioPort, 50003)
        XCTAssertEqual(status?.failed, false)
    }

    // MARK: Transmit audio

    func testPCMEncodeAndDecode() {
        XCTAssertEqual(IcomAudioPCM.encode([0, 1, -1, 0.5, 2]),
                       [0x00, 0x00, 0xFF, 0x7F, 0x01, 0x80, 0x00, 0x40, 0xFF, 0x7F],
                       "little-endian, full scale = 32767, out-of-range samples clipped")
        let samples: [Float] = [0, 0.25, -0.5, 0.999]
        let decoded = IcomAudioPCM.decode(IcomAudioPCM.encode(samples))
        for (a, b) in zip(samples, decoded) { XCTAssertEqual(a, b, accuracy: 1.0 / 16384) }
        XCTAssertEqual(IcomAudioPCM.decode([0x00, 0x40, 0x7F]).count, 1, "an odd trailing byte is ignored")
    }

    /// `n` packets of 4 bytes, each filled with its own number, so order can be checked.
    private func packets(_ range: ClosedRange<UInt8>) -> [UInt8] {
        range.flatMap { [UInt8](repeating: $0, count: 4) }
    }

    func testPacerWaitsForReserveThenSendsOneEveryInterval() {
        var pacer = TransmitPacer(packetBytes: 4)
        pacer.add(packets(1...3), now: 0)
        XCTAssertTrue(pacer.tick(now: 0).isEmpty, "nothing until 4 packets (80 ms) are gathered")
        pacer.add(packets(4...6), now: 0.001)
        XCTAssertEqual(pacer.tick(now: 0.001), [[1, 1, 1, 1]])
        XCTAssertTrue(pacer.tick(now: 0.011).isEmpty, "next packet not yet due")
        XCTAssertEqual(pacer.tick(now: 0.022), [[2, 2, 2, 2]])
        XCTAssertEqual(pacer.tick(now: 0.042), [[3, 3, 3, 3]])
        XCTAssertEqual(pacer.tick(now: 0.083), [[4, 4, 4, 4], [5, 5, 5, 5]], "a late tick catches up")
    }

    func testPacerRestartsClockAfterLongDelayAndRunsDry() {
        var pacer = TransmitPacer(packetBytes: 4)
        pacer.add(packets(1...6), now: 0)
        XCTAssertEqual(pacer.tick(now: 0).count, 1)
        XCTAssertEqual(pacer.tick(now: 1.0).count, 1, "after a long stall: one packet, no burst")
        XCTAssertEqual(pacer.tick(now: 1.021).count, 1)
        XCTAssertEqual(pacer.tick(now: 1.041).count, 1)
        XCTAssertEqual(pacer.tick(now: 1.061).count, 1)
        XCTAssertEqual(pacer.tick(now: 1.081).count, 1)
        XCTAssertTrue(pacer.tick(now: 1.101).isEmpty, "ran dry")
        pacer.add(packets(7...8), now: 1.11)
        XCTAssertTrue(pacer.tick(now: 1.121).isEmpty, "the reserve is gathered again first")
    }

    func testPacerDropsOldBacklog() {
        var pacer = TransmitPacer(packetBytes: 4)
        pacer.add(packets(1...20), now: 0)
        XCTAssertEqual(pacer.tick(now: 0), [[17, 17, 17, 17]], "only the newest 4 packets are kept")
        XCTAssertEqual(pacer.pending.count, 3 * 4)
    }

    func testPacerIdleAfterHalfASecond() {
        var pacer = TransmitPacer(packetBytes: 4)
        pacer.add(packets(1...1), now: 10)
        XCTAssertFalse(pacer.isIdle(now: 10.4))
        XCTAssertTrue(pacer.isIdle(now: 10.6))
        pacer.reset()
        XCTAssertTrue(pacer.pending.isEmpty)
    }

    func testPacerSendsAClipWhole() {
        var pacer = TransmitPacer(packetBytes: 4)
        pacer.add(packets(1...40), now: 0, live: false)                    // 0.8 s, a packet's worth of audio
        var sent: [[UInt8]] = []
        var t = 0.0
        while t < 0.6 {
            sent += pacer.tick(now: t)
            t += 0.0201
        }
        XCTAssertFalse(pacer.isIdle(now: t), "not idle while the rest of the clip is waiting")
        while t < 1.2 {
            sent += pacer.tick(now: t)
            t += 0.0201
        }
        XCTAssertEqual(sent.count, 40, "nothing dropped from a clip")
        XCTAssertEqual(sent.first, [1, 1, 1, 1])
        XCTAssertEqual(sent.last, [40, 40, 40, 40])
        XCTAssertTrue(pacer.isIdle(now: t))
    }
}
