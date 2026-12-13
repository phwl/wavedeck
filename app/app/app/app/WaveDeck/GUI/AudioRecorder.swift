// GUI LAYER
//
// Records the radio's received audio to WAV files (16-bit mono, at the radio's audio rate),
// for building test signals and studying decoders.
//
// Files go to Documents/Recordings. On the iPad they appear in the Files app under
// On My iPad > WaveDeck (Info.plist: UIFileSharingEnabled, LSSupportsOpeningDocumentsInPlace);
// they can also be shared from the Packet screen.

import Foundation

@MainActor
final class AudioRecorder: ObservableObject {

    @Published private(set) var isRecording = false
    @Published private(set) var seconds = 0.0
    @Published private(set) var recordings: [URL] = []

    /// Recording stops by itself after this long (about 57 MB at 8 kHz).
    let maximumSeconds = 3600.0

    private var label = ""
    private var handle: FileHandle?
    private var fileURL: URL?
    private var sampleRate = 0.0
    private var dataBytes = 0

    static var folder: URL {
        URL.documentsDirectory.appending(path: "Recordings", directoryHint: .isDirectory)
    }

    init() {
        refresh()
    }

    /// Starts a recording; `label` goes into the file name, e.g. "145.175MHz-FM".
    /// The file is created when the first audio arrives (that fixes its sample rate).
    func start(label: String) {
        guard !isRecording else { return }
        self.label = label
        seconds = 0
        dataBytes = 0
        isRecording = true
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        if let handle {
            // Fill in the sizes left open in the header.
            try? handle.seek(toOffset: 0)
            try? handle.write(contentsOf: WAVFile.header(sampleRate: Int(sampleRate), dataBytes: dataBytes))
            try? handle.close()
        }
        handle = nil
        fileURL = nil
        refresh()
    }

    /// Received audio, while recording.
    func write(_ block: AudioBlock) {
        guard isRecording, !block.samples.isEmpty else { return }
        if handle == nil {
            guard open(sampleRate: block.sampleRate) else { stop(); return }
        } else if block.sampleRate != sampleRate {
            stop()                                  // a WAV file has one sample rate
            return
        }
        let bytes = WAVFile.pcm16(block.samples)
        try? handle?.write(contentsOf: bytes)
        dataBytes += bytes.count
        seconds = Double(dataBytes / 2) / sampleRate
        if seconds >= maximumSeconds { stop() }
    }

    func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        refresh()
    }

    func refresh() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        recordings = files.filter { $0.pathExtension.lowercased() == "wav" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }     // newest first
    }

    private func open(sampleRate: Double) -> Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "WaveDeck-\(formatter.string(from: Date()))\(label.isEmpty ? "" : "-" + label).wav"
        let url = Self.folder.appending(path: name)
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            guard FileManager.default.createFile(
                atPath: url.path(percentEncoded: false),
                contents: WAVFile.header(sampleRate: Int(sampleRate), dataBytes: 0)) else { return false }
            handle = try FileHandle(forWritingTo: url)
            try handle?.seekToEnd()
        } catch {
            return false
        }
        fileURL = url
        self.sampleRate = sampleRate
        return true
    }
}

/// Minimal WAV (RIFF) support: 16-bit PCM, mono for writing; mono or the first channel
/// of a multi-channel file for reading.
enum WAVFile {

    static func header(sampleRate: Int, dataBytes: Int) -> Data {
        var d = Data()
        func text(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        text("RIFF"); u32(36 + dataBytes); text("WAVE")
        text("fmt "); u32(16); u16(1); u16(1)             // PCM, mono
        u32(sampleRate); u32(sampleRate * 2); u16(2); u16(16)
        text("data"); u32(dataBytes)
        return d
    }

    /// -1...1 samples to 16-bit little-endian PCM.
    static func pcm16(_ samples: [Float]) -> Data {
        var d = Data(count: samples.count * 2)
        for (i, s) in samples.enumerated() {
            let v = UInt16(bitPattern: Int16(clamping: Int((max(-1, min(1, s)) * 32767).rounded())))
            d[2 * i] = UInt8(truncatingIfNeeded: v)
            d[2 * i + 1] = UInt8(truncatingIfNeeded: v >> 8)
        }
        return d
    }

    struct Audio {
        let samples: [Float]
        let sampleRate: Double
    }

    enum ReadError: Error { case notWAV, unsupported }

    static func read(_ url: URL) throws -> Audio {
        try read(Data(contentsOf: url))
    }

    static func read(_ data: Data) throws -> Audio {
        let b = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        func tag(_ i: Int) -> String { String(decoding: b[i..<i + 4], as: UTF8.self) }
        guard b.count >= 12, tag(0) == "RIFF", tag(8) == "WAVE" else { throw ReadError.notWAV }
        var channels = 0, rate = 0, bits = 0, format = 0
        var i = 12
        while i + 8 <= b.count {
            let size = u32(i + 4)
            let body = i + 8
            if tag(i) == "fmt ", body + 16 <= b.count {
                format = u16(body); channels = u16(body + 2); rate = u32(body + 4); bits = u16(body + 14)
            } else if tag(i) == "data" {
                guard format == 1 || format == 0xFFFE, bits == 16, channels >= 1, rate > 0 else {
                    throw ReadError.unsupported
                }
                let end = min(b.count, body + size)
                let frame = 2 * channels
                var samples: [Float] = []
                samples.reserveCapacity((end - body) / frame)
                var j = body
                while j + 1 < end {
                    samples.append(Float(Int16(bitPattern: UInt16(u16(j)))) / 32768)
                    j += frame
                }
                return Audio(samples: samples, sampleRate: Double(rate))
            }
            i = body + size + (size & 1)                  // chunks are padded to even sizes
        }
        throw ReadError.notWAV
    }
}
