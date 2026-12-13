// GUI LAYER
//
// Packet radio receive: feeds the radio's audio to the PacketReceiver (the TNC) and keeps
// what was heard: a log of frames for the monitor, and the APRS stations with their
// latest position and report.

import Foundation

struct HeardFrame: Identifiable, Sendable {
    let id: Int
    let time: Date
    let frame: AX25Frame
    let report: APRSReport?
    /// From a recording rather than the radio.
    let fromRecording: Bool
}

struct HeardStation: Identifiable, Sendable {
    let id: String                              // call sign with SSID
    var position: APRSPosition?
    var lastReport: APRSPacket
    var lastHeard: Date
    var count: Int
}

@MainActor
final class PacketModel: ObservableObject {

    /// Decode packets from the received audio. Kept between launches.
    @Published var decoding: Bool {
        didSet {
            UserDefaults.standard.set(decoding, forKey: "packetDecoding")
            if !decoding { receiver = nil }
        }
    }
    @Published private(set) var frames: [HeardFrame] = []          // newest first
    @Published private(set) var stations: [String: HeardStation] = [:]

    private let maxFrames = 1000
    private var nextID = 0
    private var receiver: PacketReceiver?

    init() {
        decoding = UserDefaults.standard.object(forKey: "packetDecoding") as? Bool ?? false
    }

    /// Stations, most recently heard first.
    var stationList: [HeardStation] {
        stations.values.sorted { $0.lastHeard > $1.lastHeard }
    }

    /// Received audio from the radio.
    func process(_ block: AudioBlock) {
        guard decoding else { return }
        if receiver?.sampleRate != block.sampleRate {
            receiver = PacketReceiver(sampleRate: block.sampleRate)
        }
        guard var r = receiver else { return }
        let decoded = r.process(block.samples)
        receiver = r
        for frame in decoded { add(frame, fromRecording: false) }
    }

    /// Decodes a WAV recording and adds what it holds. Returns the number of frames.
    @discardableResult
    func decode(recording url: URL) throws -> Int {
        let audio = try WAVFile.read(url)
        var r = PacketReceiver(sampleRate: audio.sampleRate)
        let decoded = r.process(audio.samples)
        for frame in decoded { add(frame, fromRecording: true) }
        return decoded.count
    }

    func clear() {
        frames.removeAll()
        stations.removeAll()
    }

    private func add(_ frame: AX25Frame, fromRecording: Bool) {
        let now = Date()
        let report = frame.isUI ? APRSReport(frame: frame) : nil
        frames.insert(HeardFrame(id: nextID, time: now, frame: frame, report: report,
                                 fromRecording: fromRecording), at: 0)
        nextID += 1
        if frames.count > maxFrames { frames.removeLast(frames.count - maxFrames) }

        guard let report else { return }
        // An object or item is listed under its own name.
        let key: String
        switch report.packet {
        case .object(let name, _, _), .item(let name, _, _): key = name
        default: key = report.source
        }
        var station = stations[key] ?? HeardStation(id: key, position: nil, lastReport: report.packet,
                                                    lastHeard: now, count: 0)
        if let position = report.packet.position { station.position = position }
        station.lastReport = report.packet
        station.lastHeard = now
        station.count += 1
        stations[key] = station
    }
}
