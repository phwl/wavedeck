// GUI LAYER
//
// The Packet screen: switch the packet decoder on, record the received audio, and look at
// what was heard as raw frames (Monitor), APRS stations (Stations), on a map (Map), or
// decode a saved recording (Recordings). Beacon sets up and sends APRS position reports;
// Messages holds APRS conversations.

import SwiftUI
import MapKit
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

struct PacketView: View {
    @ObservedObject var store: RadioStore
    @ObservedObject var packet: PacketModel
    @ObservedObject var recorder: AudioRecorder
    @ObservedObject var messages: MessageCenter
    /// Closes the iPad side panel. (On the Mac, Done closes the Packet window.)
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    static let windowID = "packet"

    enum Tab: String, CaseIterable, Identifiable {
        case monitor = "Monitor", stations = "Stations", map = "Map", messages = "Messages", beacon = "Beacon",
             recordings = "Recordings"
        var id: String { rawValue }
    }
    @State private var tab = Tab.monitor
    @State private var decodeMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                controls
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { tab in
                        Text(tab == .messages && messages.unreadTotal > 0
                             ? "Messages (\(messages.unreadTotal))" : tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
                Divider()
                switch tab {
                case .monitor: monitor
                case .stations: stationList
                case .map: map
                case .messages: MessagesView(center: messages, ownCall: packet.beacon.source?.text)
                case .beacon: beaconForm
                case .recordings: recordingList
                }
            }
            .navigationTitle("Packet")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if let onClose { onClose() } else { dismiss() }
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 480)
        #endif
    }

    // MARK: Controls

    /// Received audio packets lost on the network or arriving too late, since connecting.
    /// Lost ones are filled with silence, which corrupts any packet being heard at the time.
    private var audioLossText: some View {
        let lost = store.receivedAudioLoss.lost, late = store.receivedAudioLoss.late
        return Text(lost + late == 0 ? "No audio lost" : "Audio: \(lost) lost, \(late) late")
            .foregroundStyle(lost + late == 0 ? Color.secondary : Color.orange)
            .monospacedDigit()
            .help("Received audio packets lost on Wi-Fi (replaced by silence) or arriving too late to be "
                  + "put in order, since connecting. A loss during a packet corrupts that packet.")
    }


    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Toggle("Decode packet (1200 baud)", isOn: $packet.decoding)
                    .fixedSize()
                if packet.decoding {
                    Circle()
                        .fill(packet.hearingPacket ? Color.green : Color.secondary.opacity(0.3))
                        .frame(width: 10, height: 10)
                        .help(packet.hearingPacket ? "Packet being heard (channel busy)" : "Channel clear")
                }
                Button {
                    if recorder.isRecording { recorder.stop() } else { recorder.start(label: recordingLabel) }
                } label: {
                    if recorder.isRecording {
                        Label("Stop  \(Self.duration(recorder.seconds))", systemImage: "stop.circle.fill")
                            .foregroundStyle(.red)
                    } else {
                        Label("Record audio", systemImage: "record.circle")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!store.rig.isConnected && !recorder.isRecording)
                Spacer()
                Text("\(packet.frames.count) frames, \(packet.stations.count) stations")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                audioLossText
                Button("Clear") { packet.clear() }
                    .disabled(packet.frames.isEmpty)
            }
            Text("APRS in Australia: 145.175 MHz FM, squelch open (SQL fully anticlockwise) so that no packet start is cut off.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    /// "145.175MHz-FM" for the recording's file name.
    private var recordingLabel: String {
        var parts: [String] = []
        if let hz = store.rig.frequencyHz { parts.append(String(format: "%.3fMHz", Double(hz) / 1_000_000)) }
        if let mode = store.rig.mode { parts.append(mode.name) }
        return parts.joined(separator: "-")
    }

    // MARK: Monitor

    private var monitor: some View {
        List(packet.frames) { heard in
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(heard.time, format: .dateTime.hour().minute().second())
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text(heard.frame.source.text).bold()
                    switch heard.origin {
                    case .recording: Text("recording").font(.caption2).foregroundStyle(.orange)
                    case .sent: Text("sent").font(.caption2).foregroundStyle(.red)
                    case .radio: EmptyView()
                    }
                    if let summary = heard.report?.packet.summary {
                        Text(summary).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Text(heard.frame.monitorText)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
        }
        .overlay {
            if packet.frames.isEmpty {
                Text(packet.decoding ? "Listening…" : "Switch on Decode packet to start.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Stations

    private var stationList: some View {
        List(packet.stationList) { station in
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(station.id).bold()
                    Spacer()
                    Text(station.lastHeard, format: .dateTime.hour().minute().second())
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text("×\(station.count)").foregroundStyle(.secondary).monospacedDigit()
                }
                if let p = station.position {
                    Text(Self.describe(p)).font(.caption).monospacedDigit()
                }
                Text(station.lastReport.summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }

    // MARK: Map

    private struct Pin: Identifiable {
        let id: String
        let coordinate: CLLocationCoordinate2D
    }

    private var pins: [Pin] {
        packet.stationList.compactMap { s in
            s.position.map { Pin(id: s.id, coordinate: CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)) }
        }
    }

    private var map: some View {
        Map(initialPosition: .automatic) {
            ForEach(pins) { pin in
                Marker(pin.id, coordinate: pin.coordinate)
            }
        }
        .overlay(alignment: .top) {
            if pins.isEmpty {
                Text("No positions heard yet.")
                    .padding(8)
                    .background(.thinMaterial, in: Capsule())
                    .padding()
            }
        }
    }

    // MARK: Beacon

    private var beaconForm: some View {
        Form {
            Section("Station") {
                TextField("Call sign, e.g. VK2APL-7", text: $packet.beacon.callsign)
                    .plainTextEntry()
                Picker("Symbol", selection: $packet.beacon.symbol) {
                    ForEach(BeaconSettings.symbols) { Text($0.name).tag($0.code) }
                }
                TextField("Comment", text: $packet.beacon.comment)
                    .reportsTextEditing()
                TextField("Path, e.g. WIDE1-1,WIDE2-1", text: $packet.beacon.path)
                    .plainTextEntry()
            }
            Section("Position") {
                Picker("Position from", selection: $packet.beacon.positionSource) {
                    ForEach(BeaconSettings.PositionSource.allCases) { Text($0.name).tag($0) }
                }
                if packet.beacon.positionSource == .radio {
                    if let p = store.freshRadioPosition {
                        Text(radioPositionText(p)).monospacedDigit()
                    } else {
                        Text("No GPS position from the radio. Its GPS must be on (GPS > GPS Set > GPS Select) and have a fix.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Read position") { store.readPosition() }
                } else if packet.beacon.positionSource == .device {
                    if let p = packet.location.position {
                        Text(String(format: "%.5f, %.5f  (±%.0f m)", p.latitude, p.longitude, p.accuracyMetres))
                            .monospacedDigit()
                    } else {
                        Text(packet.location.isDenied ? "Location access is off for WaveDeck." : "No position yet.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Get location") { packet.location.start() }
                } else {
                    TextField("Latitude, e.g. -33.8688", text: $packet.beacon.fixedLatitude)
                        .plainTextEntry(numeric: true)
                    TextField("Longitude, e.g. 151.2093", text: $packet.beacon.fixedLongitude)
                        .plainTextEntry(numeric: true)
                }
            }
            Section {
                Picker("Beacon interval", selection: intervalBinding) {
                    ForEach(BeaconSettings.intervals, id: \.self) { Text(BeaconSettings.intervalText($0)).tag($0) }
                }
                Stepper("TX delay \(packet.beacon.txDelayMilliseconds) ms",
                        value: $packet.beacon.txDelayMilliseconds, in: 100...1000, step: 50)
                HStack {
                    Button("Send beacon now") { packet.sendBeaconNow() }
                        .buttonStyle(.borderedProminent)
                    Toggle("Beacon every \(BeaconSettings.intervalText(packet.beacon.beaconInterval))",
                           isOn: $packet.beaconing)
                }
                if let last = packet.lastBeacon {
                    Text("Last beacon \(PacketModel.timeText(last))").foregroundStyle(.secondary)
                }
                if let status = packet.sendStatus {
                    Text(status).foregroundStyle(.secondary)
                }
                if let warning = radioWarning {
                    Text(warning).foregroundStyle(.orange)
                }
                if packet.beacon.beaconInterval < 600 {
                    Text("Intervals under 10 minutes are for testing. On a shared APRS channel they take airtime from other stations.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Sending")
            } footer: {
                Text("Packets are sent only while TX is switched on in the main window, and only when no packet is being heard (decoding must be on for that). TX delay is the run of flags sent before each packet: time for the radio to key up and for other receivers to lock on. Set \(store.profile.networkAudioName) MOD Level on the radio for about 3 kHz deviation.")
            }
        }
    }

    /// The interval picker shows the effective interval (the default for older settings).
    private var intervalBinding: Binding<Int> {
        Binding(get: { packet.beacon.beaconInterval },
                set: { packet.beacon.intervalSeconds = $0 })
    }

    /// A reminder when the radio is clearly not set up for APRS on 2 m.
    private var radioWarning: String? {
        if !store.transmitEnabled { return "TX is switched off in the main window." }
        if let mode = store.rig.mode, mode != .fm { return "The radio is in \(mode.name); APRS on 2 m uses FM." }
        return nil
    }

    // MARK: Recordings

    private var recordingList: some View {
        List {
            Section {
                ForEach(recorder.recordings, id: \.self) { url in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(url.lastPathComponent).font(.callout)
                            Text(Self.size(of: url)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Decode") { decode(url) }
                            .buttonStyle(.bordered)
                        ShareLink(item: RecordingFile(url: url),
                                  preview: SharePreview(url.lastPathComponent)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                        #if os(macOS)
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        } label: {
                            Image(systemName: "folder")
                        }
                        .buttonStyle(.bordered)
                        .help("Show in Finder")
                        #endif
                        Button(role: .destructive) { recorder.delete(url) } label: { Image(systemName: "trash") }
                            .buttonStyle(.bordered)
                    }
                }
            } footer: {
                Text(decodeMessage ?? Self.recordingsHint)
            }
        }
        .onAppear { recorder.refresh() }
    }

    private func decode(_ url: URL) {
        do {
            let count = try packet.decode(recording: url)
            decodeMessage = "\(url.lastPathComponent): \(count) frame\(count == 1 ? "" : "s") decoded (see Monitor)."
        } catch {
            decodeMessage = "\(url.lastPathComponent) could not be read as a 16-bit WAV file."
        }
    }

    // MARK: Formatting

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func size(of url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    static func describe(_ p: APRSPosition) -> String {
        var text = String(format: "%.4f°%@  %.4f°%@", abs(p.latitude), p.latitude < 0 ? "S" : "N",
                          abs(p.longitude), p.longitude < 0 ? "W" : "E")
        if let course = p.courseDegrees { text += "  \(course)°" }
        if let knots = p.speedKnots, knots > 0 { text += String(format: "  %.0f kn", knots) }
        return text
    }
}

extension APRSPacket {
    /// One line for the lists.
    var summary: String {
        switch self {
        case .position(let p): return p.comment.isEmpty ? "position" : p.comment
        case .object(let name, let alive, _): return "object \(name)\(alive ? "" : " (killed)")"
        case .item(let name, let alive, _): return "item \(name)\(alive ? "" : " (killed)")"
        case .message(let to, let text, _): return "to \(to): \(text)"
        case .status(let text): return text
        case .other(let text): return text
        }
    }
}

extension PacketView {
    #if os(macOS)
    static let recordingsHint = "16-bit WAV files at the radio's audio rate. The folder button shows a recording in the Finder."
    #else
    static let recordingsHint = "16-bit WAV files at the radio's audio rate. They are also in the Files app, under On My iPad > WaveDeck > Recordings."
    #endif
}

/// A recording, shared as a WAV file. (Sharing a bare file URL can fail on the Mac, where the
/// sandbox may not let the receiving service read it; a file representation is copied out.)
struct RecordingFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .wav) { file in
            SentTransferredFile(file.url)
        }
    }
}

extension PacketView {
    /// "-33.86500, 151.20900  42 m  12 km/h", from the radio's GPS.
    func radioPositionText(_ p: RadioPosition) -> String {
        var text = String(format: "%.5f, %.5f", p.latitude, p.longitude)
        if let altitude = p.altitudeMetres { text += String(format: "  %.0f m", altitude) }
        if let speed = p.speedKmh, speed >= 1 { text += String(format: "  %.0f km/h", speed) }
        return text
    }
}
