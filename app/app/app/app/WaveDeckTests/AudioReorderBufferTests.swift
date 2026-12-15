import XCTest
@testable import WaveDeck

/// Received audio is put back in sequence order, gaps are filled with silence, and late or
/// idle sequence numbers are handled without shifting the timing.
final class AudioReorderBufferTests: XCTestCase {

    private func block(_ k: Int) -> [Float] { [Float](repeating: Float(k), count: 3) }
    private func firsts(_ blocks: [[Float]]) -> [Float] { blocks.map { $0[0] } }

    func testInOrderPassesStraightThrough() {
        var b = AudioReorderBuffer()
        XCTAssertEqual(firsts(b.add(seq: 1, samples: block(1))), [1])
        XCTAssertEqual(firsts(b.add(seq: 2, samples: block(2))), [2])
        XCTAssertEqual(firsts(b.add(seq: 3, samples: block(3))), [3])
        XCTAssertEqual(b.lostPackets, 0)
        XCTAssertEqual(b.latePackets, 0)
    }

    func testOutOfOrderIsReordered() {
        var b = AudioReorderBuffer()
        var out: [[Float]] = []
        for k in [1, 3, 2, 4] { out += b.add(seq: UInt16(k), samples: block(k)) }
        XCTAssertEqual(firsts(out), [1, 2, 3, 4])
        XCTAssertEqual(b.lostPackets, 0)
    }

    func testLostPacketBecomesSilenceAndLateCopyIsDropped() {
        var b = AudioReorderBuffer(depth: 4)
        var out: [[Float]] = []
        for k in [1, 3, 4, 5, 6, 7] { out += b.add(seq: UInt16(k), samples: block(k)) }
        XCTAssertEqual(firsts(out), [1, 0, 3, 4, 5, 6, 7])       // 2 filled with silence
        XCTAssertEqual(out[1].count, 3)                           // of the usual length
        XCTAssertEqual(b.lostPackets, 1)
        XCTAssertTrue(b.add(seq: 2, samples: block(2)).isEmpty)  // too late now
        XCTAssertEqual(b.latePackets, 1)
    }

    /// A re-sent copy arriving 11 packets (220 ms) after the gap is still put in its place.
    func testDefaultWaitCoversARetransmission() {
        var b = AudioReorderBuffer()
        var out = b.add(seq: 1, samples: block(1))
        for k in 3...13 { out += b.add(seq: UInt16(k), samples: block(k)) }
        XCTAssertEqual(firsts(out), [1])                          // still waiting for 2
        out += b.add(seq: 2, samples: block(2))
        XCTAssertEqual(firsts(out), (1...13).map(Float.init))
        XCTAssertEqual(b.lostPackets, 0)
        XCTAssertEqual(b.latePackets, 0)
    }

    /// A second copy of a packet already played (requested while it was only delayed) is a
    /// duplicate, not a late packet.
    func testDuplicateOfPlayedPacketIsNotLate() {
        var b = AudioReorderBuffer()
        var out: [[Float]] = []
        for k in [1, 3, 2, 4] { out += b.add(seq: UInt16(k), samples: block(k)) }
        XCTAssertTrue(b.add(seq: 2, samples: block(2)).isEmpty)  // the re-sent copy
        XCTAssertEqual(firsts(out), [1, 2, 3, 4])
        XCTAssertEqual(b.latePackets, 0)
        XCTAssertEqual(b.duplicatePackets, 1)
    }

    func testIdleSequenceNumberIsNotALoss() {
        var b = AudioReorderBuffer()
        let out = b.add(seq: 1, samples: block(1)) + b.skip(seq: 2) + b.add(seq: 3, samples: block(3))
        XCTAssertEqual(firsts(out), [1, 3])
        XCTAssertEqual(b.lostPackets, 0)
    }

    func testWrapRoundWithAndWithoutZero() {
        var b = AudioReorderBuffer()
        var out = b.add(seq: 65534, samples: block(1)) + b.add(seq: 65535, samples: block(2))
        out += b.add(seq: 0, samples: block(3)) + b.add(seq: 1, samples: block(4))
        XCTAssertEqual(firsts(out), [1, 2, 3, 4])

        var c = AudioReorderBuffer()
        var skipped = c.add(seq: 65535, samples: block(1))
        skipped += c.add(seq: 1, samples: block(2)) + c.add(seq: 2, samples: block(3))
        XCTAssertEqual(firsts(skipped), [1, 2, 3])                // no packet 0: nothing lost
        XCTAssertEqual(c.lostPackets, 0)
    }
}
