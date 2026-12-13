// CI-V CODEC LAYER
// A CI-V frame:  FE FE <to> <from> <command> [<subcommand>] [<data>…] FD

import Foundation

struct CIVFrame: Equatable, Sendable {
    static let preamble: UInt8 = 0xFE
    static let terminator: UInt8 = 0xFD
    static let broadcastAddress: UInt8 = 0x00   // the radio's "transceive" change reports

    var to: UInt8
    var from: UInt8
    var body: [UInt8]          // command, optional subcommand, data

    /// Bytes ready to hand to a RadioLink.
    var encoded: [UInt8] {
        [Self.preamble, Self.preamble, to, from] + body + [Self.terminator]
    }

    /// True if the body starts with `code` (e.g. CIVCode.readFrequency).
    func matches(_ code: [UInt8]) -> Bool {
        body.starts(with: code)
    }

    /// Body bytes after `code`.
    func data(after code: [UInt8]) -> [UInt8] {
        Array(body.dropFirst(code.count))
    }
}

/// Reassembles CI-V frames from a stream of byte chunks.
/// The only stateful type in this layer: it keeps a partial frame between chunks.
final class CIVFrameParser {
    private var buffer: [UInt8] = []
    private let maxBuffer = 4096

    func feed(_ bytes: [UInt8]) -> [CIVFrame] {
        buffer.append(contentsOf: bytes)
        var frames: [CIVFrame] = []

        while let start = preambleIndex() {
            guard let end = buffer[start...].firstIndex(of: CIVFrame.terminator) else {
                buffer.removeFirst(start)                              // wait for the rest
                if buffer.count > maxBuffer { buffer.removeAll() }     // runaway garbage
                return frames
            }
            var inner = Array(buffer[(start + 2)..<end])
            while inner.first == CIVFrame.preamble { inner.removeFirst() }   // extra preambles
            if inner.count >= 3 {
                frames.append(CIVFrame(to: inner[0], from: inner[1], body: Array(inner[2...])))
            }
            buffer.removeFirst(end + 1)
        }

        // No preamble left: keep a lone trailing FE, it may be the first half of one.
        buffer = buffer.last == CIVFrame.preamble ? [CIVFrame.preamble] : []
        return frames
    }

    private func preambleIndex() -> Int? {
        guard buffer.count >= 2 else { return nil }
        for i in 0..<(buffer.count - 1) where buffer[i] == CIVFrame.preamble && buffer[i + 1] == CIVFrame.preamble {
            return i
        }
        return nil
    }
}
