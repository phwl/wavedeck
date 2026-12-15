// GUI LAYER
//
// Packet radio: the software TNC's two halves as the screen uses them.
//   Receive: the radio's audio is fed to the PacketReceiver; heard frames are logged for
//            the monitor, and APRS stations are kept with their latest position and report.
//   Send:    frames wait in a queue and are sent with p-persistent CSMA (wait until no
//            packet is being heard, then transmit with probability 0.63 in each 100 ms
//            slot), as a prepared clip of AFSK audio (RadioStore.transmitClip).
//            The APRS beacon builds position reports from the radio's GPS, this device's
//            location or a fixed position.
//   Messages: APRS messages to this station go to the MessageCenter, which sends its
//            acknowledgements and messages through the same queue.

import Foundation

struct HeardFrame: Identifiable, Sendable {
    enum Origin: Sendable { case radio, recording, sent }
    let id: Int
    let time: Date
    let frame: AX25Frame
    let report: APRSReport?
    let origin: Origin
}

struct HeardStation: Identifiable, Sendable {
    let id: String                              // call sign with SSID, or object name
    var position: APRSPosition?
    var lastReport: APRSPacket
    var lastHeard: Date
    var count: Int
}

/// What the APRS beacon sends. Saved between launches.
struct BeaconSettings: Codable, Equatable, Sendable {
    var callsign = ""                           // "VK2APL" or "VK2APL-7"
    var path = "WIDE1-1,WIDE2-1"
    var symbol = "/>"                           // symbol table and code
    var comment = "WaveDeck"
    var useDeviceLocation = true
    /// Take the position from the radio's GPS (nil in settings saved by earlier versions).
    var useRadioGPS: Bool?
    var fixedLatitude = ""                      // decimal degrees as typed, south negative
    var fixedLongitude = ""                     // decimal degrees as typed, west negative
    /// Seconds between beacons (nil: the default). Optional so that settings saved by
    /// earlier versions, which stored minutes, still load.
    var intervalSeconds: Int?
    var txDelayMilliseconds = 300

    /// Destination call sign: "APZ" marks experimental software in APRS.
    static let destination = AX25Address(call: "APZWDK")

    struct Symbol: Identifiable, Sendable {
        let code: String                        // table and code, e.g. "/>"
        let name: String
        var id: String { code }
    }
    static let symbols: [Symbol] = [
        Symbol(code: "/>", name: "Car"), Symbol(code: "/[", name: "Person"), Symbol(code: "/-", name: "House"),
        Symbol(code: "/b", name: "Bicycle"), Symbol(code: "/<", name: "Motorcycle"), Symbol(code: "/Y", name: "Yacht"),
        Symbol(code: "/s", name: "Boat"), Symbol(code: "/k", name: "Truck"), Symbol(code: "/'", name: "Aircraft")
    ]
    /// Choices for the interval, in seconds. Below 10 minutes is for testing: on a shared
    /// APRS channel short intervals take time from other stations.
    static let intervals = [30, 60, 120, 300, 600, 900, 1200, 1800, 3600]
    static let minimumInterval = 30

    /// Seconds between beacons, never below the minimum.
    var beaconInterval: Int {
        max(intervalSeconds ?? 1800, Self.minimumInterval)
    }

    /// "30 s", "2 min", "1 h".
    static func intervalText(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        if seconds < 3600 { return "\(seconds / 60) min" }
        return "\(seconds / 3600) h"
    }

    var source: AX25Address? {
        AX25Address(callsign.trimmingCharacters(in: .whitespaces).uppercased())
    }

    /// The digipeater path, or nil if any entry is not a valid call sign.
    var pathAddresses: [AX25Address]? {
        let entries = path.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .filter { !$0.isEmpty }
        let addresses = entries.compactMap { AX25Address($0) }
        return addresses.count == entries.count && addresses.count <= 8 ? addresses : nil
    }

    /// Where the beacon's position comes from.
    enum PositionSource: String, CaseIterable, Identifiable, Sendable {
        case radio, device, fixed
        var id: String { rawValue }
        var name: String {
            switch self {
            case .radio: return "Radio GPS"
            case .device: return "This device"
            case .fixed: return "Fixed"
            }
        }
    }

    var positionSource: PositionSource {
        get { useRadioGPS == true ? .radio : (useDeviceLocation ? .device : .fixed) }
        set {
            useRadioGPS = newValue == .radio
            useDeviceLocation = newValue == .device
        }
    }

    var fixedPosition: (latitude: Double, longitude: Double)? {
        guard let lat = Double(fixedLatitude.trimmingCharacters(in: .whitespaces)),
              let lon = Double(fixedLongitude.trimmingCharacters(in: .whitespaces)),
              abs(lat) <= 90, abs(lon) <= 180 else { return nil }
        return (lat, lon)
    }
}

@MainActor
final class PacketModel: ObservableObject {

    // MARK: Receive

    /// Decode packets from the received audio. Kept between launches.
    @Published var decoding: Bool {
        didSet {
            Stored.set(decoding, "packetDecoding")
            if !decoding {
                receiver = nil
                hearingPacket = false
            }
        }
    }
    @Published private(set) var frames: [HeardFrame] = []          // newest first
    @Published private(set) var stations: [String: HeardStation] = [:]
    /// A packet is being heard right now (for the indicator; CSMA reads the receiver directly).
    @Published private(set) var hearingPacket = false

    private let maxFrames = 1000
    private var nextID = 0
    private var receiver: PacketReceiver?

    // MARK: Send

    @Published var beacon: BeaconSettings {
        didSet { Stored.encode(beacon, "beaconSettings") }
    }
    /// Beacon every beacon.beaconInterval seconds. Always off at launch.
    @Published var beaconing = false {
        didSet {
            guard beaconing != oldValue else { return }
            if beaconing { startBeaconing() } else { stopBeaconing() }
        }
    }
    @Published private(set) var sendStatus: String?
    @Published private(set) var lastBeacon: Date?

    let location = LocationProvider()
    /// The radio's GPS position, if it has a recent one; and a way to ask for it now.
    /// Set by RadioStore.
    var radioPosition: () -> RadioPosition? = { nil }
    var readRadioPosition: () -> Void = {}
    let messages = MessageCenter()

    /// Set by RadioStore: keys the radio and sends a prepared clip; `make` is given the sample rate.
    var transmitClip: ((_ make: (Double) -> [Float]) -> RadioStore.ClipTransmission)?

    private let slotSeconds = 0.1
    private let persistence = 0.63              // p = 160/256, the usual default
    private let maximumWait = 15.0              // give up if the channel stays busy this long
    private var sendQueue: [AX25Frame] = []
    private var sendTask: Task<Void, Never>?
    private var beaconTask: Task<Void, Never>?

    init() {
        decoding = Stored.value("packetDecoding", default: false)
        beacon = Stored.decoded(BeaconSettings.self, "beaconSettings") ?? BeaconSettings()
        messages.sendFrame = { [weak self] frame in self?.send(frame) }
        messages.ownCall = { [weak self] in self?.beacon.source }
        messages.path = { [weak self] in self?.beacon.pathAddresses ?? [] }
    }

    /// Stations, most recently heard first.
    var stationList: [HeardStation] {
        stations.values.sorted { $0.lastHeard > $1.lastHeard }
    }

    /// A packet is being heard (only known while decoding is on).
    var channelBusy: Bool { receiver?.channelBusy ?? false }

    // MARK: Receiving

    /// Received audio from the radio.
    func process(_ block: AudioBlock) {
        guard decoding else { return }
        if receiver?.sampleRate != block.sampleRate {
            receiver = PacketReceiver(sampleRate: block.sampleRate)
        }
        guard var r = receiver else { return }
        let decoded = r.process(block.samples)
        receiver = r
        if r.channelBusy != hearingPacket { hearingPacket = r.channelBusy }
        for frame in decoded { record(frame, origin: .radio) }
    }

    /// Decodes a WAV recording and adds what it holds. Returns the number of frames.
    @discardableResult
    func decode(recording url: URL) throws -> Int {
        let audio = try WAVFile.read(url)
        var r = PacketReceiver(sampleRate: audio.sampleRate)
        let decoded = r.process(audio.samples)
        for frame in decoded { record(frame, origin: .recording) }
        return decoded.count
    }

    func clear() {
        frames.removeAll()
        stations.removeAll()
    }

    private func record(_ frame: AX25Frame, origin: HeardFrame.Origin) {
        let now = Date()
        let report = frame.isUI ? APRSReport(frame: frame) : nil
        frames.insert(HeardFrame(id: nextID, time: now, frame: frame, report: report, origin: origin), at: 0)
        nextID += 1
        if frames.count > maxFrames { frames.removeLast(frames.count - maxFrames) }

        guard let report, origin != .sent else { return }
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

        // Messages from the radio (not from recordings, which must never be acknowledged).
        if origin == .radio, case .message(let addressee, let text, let number) = report.packet {
            messages.received(from: report.source, addressee: addressee, text: text, number: number)
        }
    }

    // MARK: Sending

    /// Queues a frame; it is sent when the channel is clear.
    func send(_ frame: AX25Frame) {
        sendQueue.append(frame)
        guard sendTask == nil else { return }
        sendTask = Task { [weak self] in
            await self?.sendQueued()
            self?.sendTask = nil
        }
    }

    private func sendQueued() async {
        while !sendQueue.isEmpty {
            let frame = sendQueue.removeFirst()
            guard await waitForClearChannel() else {
                if Task.isCancelled { return }
                sendStatus = "Channel busy for \(Int(maximumWait)) s: packet not sent."
                continue
            }
            let flags = AFSKModulator.flags(forMilliseconds: Double(beacon.txDelayMilliseconds))
            let outcome = transmitClip?({ rate in
                AFSKModulator.audio(for: frame.bytes, sampleRate: rate, leadingFlags: flags)
            }) ?? .refused("Not connected to the radio.")
            switch outcome {
            case .refused(let reason):
                sendStatus = "Not sent: \(reason)"
                sendQueue.removeAll()
                return
            case .started(let seconds):
                record(frame, origin: .sent)
                sendStatus = "Sent \(Self.timeText(Date()))."
                // Wait until the radio has been released before the next frame.
                try? await Task.sleep(nanoseconds: UInt64((seconds + 0.3) * 1_000_000_000))
            }
        }
    }

    /// p-persistent CSMA: waits while a packet is heard, then goes with probability p in each
    /// slot. Returns false if the channel stays busy for maximumWait, or the task is cancelled.
    private func waitForClearChannel() async -> Bool {
        let giveUp = Date().addingTimeInterval(maximumWait)
        while Date() < giveUp {
            if !channelBusy && Double.random(in: 0..<1) < persistence { return true }
            try? await Task.sleep(nanoseconds: UInt64(slotSeconds * 1_000_000_000))
            if Task.isCancelled { return false }
        }
        return false
    }

    // MARK: APRS beacon

    /// Queues one position report now. Returns false (with the reason in sendStatus) if
    /// none could be made.
    @discardableResult
    func sendBeaconNow() -> Bool {
        guard let frame = makeBeacon() else { return false }
        send(frame)
        lastBeacon = Date()
        return true
    }

    /// The position report to send, or nil (with the reason in sendStatus).
    func makeBeacon() -> AX25Frame? {
        guard let source = beacon.source else {
            sendStatus = "Enter your call sign (with an SSID if you like, e.g. VK2APL-7)."
            return nil
        }
        guard let path = beacon.pathAddresses else {
            sendStatus = "The path is not a list of call signs, e.g. WIDE1-1,WIDE2-1."
            return nil
        }
        let position: (latitude: Double, longitude: Double)
        switch beacon.positionSource {
        case .radio:
            guard let p = radioPosition() else {
                readRadioPosition()
                sendStatus = "No GPS position from the radio yet: check its GPS is on and has a fix."
                return nil
            }
            position = (p.latitude, p.longitude)
        case .device:
            guard let p = location.position else {
                location.start()
                sendStatus = location.isDenied
                    ? "Location access is off for WaveDeck. Allow it in Settings, or enter a fixed position."
                    : "Waiting for this device's location…"
                return nil
            }
            position = (p.latitude, p.longitude)
        case .fixed:
            guard let p = beacon.fixedPosition else {
                sendStatus = "Enter the fixed position in decimal degrees (south and west negative)."
                return nil
            }
            position = p
        }
        let symbol = Array(beacon.symbol)
        let info = APRSEncoder.position(latitude: position.latitude, longitude: position.longitude,
                                        symbolTable: symbol.first ?? "/", symbolCode: symbol.last ?? ">",
                                        comment: beacon.comment, messaging: true)
        return AX25Frame(destination: BeaconSettings.destination, source: source, path: path,
                         info: Array(info.utf8))
    }

    private func startBeaconing() {
        switch beacon.positionSource {
        case .device: location.start()
        case .radio: readRadioPosition()
        case .fixed: break
        }
        beaconTask?.cancel()
        beaconTask = Task { [weak self] in
            var wait = 3.0                       // the first beacon soon after switching on
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled, let self else { return }
                // No position yet, or settings incomplete: try again soon.
                wait = self.sendBeaconNow() ? Double(self.beacon.beaconInterval) : 30
            }
        }
    }

    private func stopBeaconing() {
        beaconTask?.cancel()
        beaconTask = nil
        location.stop()
    }

    // MARK: Helpers

    static func timeText(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .standard)
    }
}
