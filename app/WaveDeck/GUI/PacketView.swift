// GUI LAYER
//
// The Packet screen: switch the packet decoder on, record the received audio, and look at
// what was heard as raw frames (Monitor), APRS stations (Stations), on a map (Map), or
// decode a saved recording (Recordings).

import SwiftUI
import MapKit

struct PacketView: View {
    @ObservedObject var store: RadioStore
    @ObservedObject var packet: PacketModel
    @ObservedObject var recorder: AudioRecorder
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable, Identifiable {
        case monitor = "Monitor", stations = "Stations", map = "Map", recordings = "Recordings"
        var id: String { rawValue }
    }
    @State private var tab = Tab.monitor
    @State private var decodeMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                controls
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
                Divider()
                switch tab {
                case .monitor: monitor
                case .stations: stationList
                case .map: map
                case .recordings: recordingList
                }
            }
            .navigationTitle("Packet")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 560)
        #endif
    }

    // MARK: Controls

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Toggle("Decode packet (1200 baud)", isOn: $packet.decoding)
                    .fixedSize()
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
                    if heard.fromRecording {
                        Text("recording").font(.caption2).foregroundStyle(.orange)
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
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                            .buttonStyle(.bordered)
                        Button(role: .destructive) { recorder.delete(url) } label: { Image(systemName: "trash") }
                            .buttonStyle(.bordered)
                    }
                }
            } footer: {
                Text(decodeMessage ?? "16-bit WAV files at the radio's audio rate. On the iPad they are also in the Files app, under On My iPad > WaveDeck > Recordings.")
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
