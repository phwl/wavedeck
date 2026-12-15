// GUI LAYER
// CW keyer and transmit audio settings, as two buttons in the transmit row that open popovers.
//   CW:    text sent by the radio's keyer (CI-V 17), Stop, keying speed, pitch and break-in.
//          The radio keys CW text only with break-in on (or PTT), and only in CW or CW-R.
//   AUDIO: speech compressor, VOX and monitor, each on/off with its level.

import SwiftUI

struct CWButton: View {
    @ObservedObject var store: RadioStore
    @State private var showing = false

    var body: some View {
        Button("CW") {
            store.refreshTransmitSettings()
            showing = true
        }
        .buttonStyle(.bordered)
        .tint(store.rig.isCW ? .accentColor : .secondary)
        .help("Send CW text with the radio's keyer")
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            CWSettings(store: store)
        }
    }
}

private struct CWSettings: View {
    @ObservedObject var store: RadioStore
    @State private var text = ""
    @State private var status: String?
    /// Recently sent texts, to send again with one tap (this session only).
    @State private var recent: [String] = []

    var body: some View {
        let rig = store.rig
        VStack(alignment: .leading, spacing: 12) {
            Text("CW keyer").font(.headline)

            HStack(spacing: 8) {
                TextField("Text to send, e.g. CQ CQ DE VK2APL K", text: $text)
                    .plainTextEntry()
                    .onSubmit(sendTyped)
                Button("Send", action: sendTyped)
                    .buttonStyle(.borderedProminent)
                    .disabled(text.isEmpty)
                Button("Stop") { store.stopCW() }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .help("Stop sending at once")
            }

            if !recent.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recent, id: \.self) { item in
                            Button(item) { send(item) }
                                .font(.caption.monospaced())
                                .buttonStyle(.bordered)
                                .lineLimit(1)
                        }
                    }
                }
            }

            if let status {
                Text(status).font(.caption).foregroundStyle(.orange)
            }

            Divider()

            HStack(spacing: 6) {
                Text("Speed").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                Slider(value: store.levelBinding(.keySpeed), in: 0...255)
                    .frame(width: 180)
                Text("\(Level.wordsPerMinute(rig.levels[.keySpeed] ?? 0)) WPM")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Text("Pitch").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                Slider(value: store.levelBinding(.cwPitch), in: 0...255)
                    .frame(width: 180)
                Text("\(Level.cwPitchHz(rig.levels[.cwPitch] ?? 128)) Hz")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Text("Break-in").foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                ForEach(BreakIn.allCases, id: \.self) { breakIn in
                    FunctionChip(title: breakIn.name, isOn: rig.breakIn == breakIn,
                                 help: "OFF: text is keyed only with PTT. SEMI / FULL: the radio keys itself.") {
                        store.setFunction(.breakIn, value: breakIn.rawValue)
                    }
                }
            }

            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 420)
        .disabled(!store.rig.isConnected)
    }

    private var hint: String {
        "Letters, digits, space and ' ( ) + \" , - / : = ? @ are sent; ^ joins two letters into a "
            + "prosign (^AR). Needs TX on, CW or CW-R, and break-in (or PTT)."
    }

    private func sendTyped() {
        send(text)
    }

    private func send(_ item: String) {
        let trimmed = item.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        status = store.sendCW(trimmed)
        guard status == nil else { return }
        if store.rig.breakIn == .off { status = "Break-in is OFF: the radio sends the text only while PTT is held." }
        recent.removeAll { $0 == trimmed }
        recent.insert(trimmed, at: 0)
        if recent.count > 6 { recent.removeLast() }
        if item == text { text = "" }
    }
}

struct TransmitAudioButton: View {
    @ObservedObject var store: RadioStore
    @State private var showing = false

    var body: some View {
        Button("AUDIO") {
            store.refreshTransmitSettings()
            showing = true
        }
        .buttonStyle(.bordered)
        .tint(isAnyOn ? .accentColor : .secondary)
        .help("Speech compressor, VOX and monitor")
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            TransmitAudioSettings(store: store)
        }
    }

    private var isAnyOn: Bool {
        [RadioFunction.compressor, .vox, .monitor].contains { store.rig.isOn($0) }
    }
}

private struct TransmitAudioSettings: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        let rig = store.rig
        VStack(alignment: .leading, spacing: 12) {
            Text("Transmit audio").font(.headline)
            HStack(spacing: 6) {
                FunctionChip(title: "COMP", isOn: rig.isOn(.compressor), help: "Speech compressor (SSB)") {
                    store.toggleFunction(.compressor)
                }
                Slider(value: store.levelBinding(.compressorLevel), in: 0...255)
                    .frame(width: 160)
                Text("\(Level.compressorStep(rig.levels[.compressorLevel] ?? 0))")
                    .monospacedDigit().foregroundStyle(.secondary).frame(width: 30)
            }
            HStack(spacing: 6) {
                FunctionChip(title: "VOX", isOn: rig.isOn(.vox),
                             help: "Voice-operated transmit: the radio keys itself on speech") {
                    store.toggleFunction(.vox)
                }
                LevelSlider(title: "", value: store.levelBinding(.voxGain), width: 160)
            }
            HStack(spacing: 6) {
                FunctionChip(title: "MONI", isOn: rig.isOn(.monitor), help: "Hear your own transmit audio") {
                    store.toggleFunction(.monitor)
                }
                LevelSlider(title: "", value: store.levelBinding(.monitorLevel), width: 160)
            }
            Text("With VOX on the radio keys itself, outside this app's PTT and its time limit.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 360)
        .disabled(!store.rig.isConnected)
    }
}
