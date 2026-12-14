// GUI LAYER
// Transmit: enable switch, PTT, RF power, mic gain and the power / SWR / ALC meters.
// Transmit stays off until "TX" is switched on, so a stray key or tap cannot key the radio.

import SwiftUI

struct TransmitPanel: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ControlRow { controls; meters; message }
            VStack(alignment: .leading, spacing: 6) {
                ControlRow { controls }
                ControlRow { meters; message }
            }
        }
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Toggle("TX", isOn: $store.transmitEnabled)
                .fixedSize()
                .help("Allow transmitting from this app")

            PTTButton(store: store)

            Toggle("Latch", isOn: $store.pttToggles)
                .fixedSize()
                .controlSize(.small)
                .help("On: press once to transmit, again to stop. Off: hold to talk.")

            LevelSlider(title: "PWR", value: store.levelBinding(.rfPower))
                .disabled(!store.rig.isConnected)

            HStack(spacing: 6) {
                LevelSlider(title: "MIC", value: $store.micGain, range: 0...2, full: 1, width: 100)
                TransmitLevelBar(meter: store.transmitMeter)
                    .opacity(store.rig.transmitting ? 1 : 0.3)
            }
        }
    }

    private var meters: some View {
        let m = store.rig.transmitMeters
        return HStack(spacing: 12) {
            meterText("Po", m.powerWatts.map { String(format: "%.1f W", $0) })
            meterText("SWR", m.swr.map { String(format: "%.1f", $0) },
                      warn: (m.swr ?? 1) >= 2)
            meterText("ALC", m.alc.map { String(format: "%.0f%%", min($0, 2) * 50) },
                      warn: (m.alc ?? 0) > 1)
        }
        .opacity(store.rig.transmitting ? 1 : 0.4)
    }

    @ViewBuilder
    private var message: some View {
        if let warning = modInputWarning {
            HStack(spacing: 8) {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
                Button("Use \(store.profile.networkAudioName) audio") { store.useNetworkAudio() }
                    .controlSize(.small)
                    .help("Set the radio's MOD Input (DATA OFF MOD and DATA MOD) to \(store.profile.networkAudioName)")
            }
        } else if let text = store.transmitMessage {
            Text(text)
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(2)
        }
    }

    /// Shown when the radio would ignore audio sent from this app.
    private var modInputWarning: String? {
        guard store.rig.isConnected else { return nil }
        let profile = store.profile, network = profile.networkModSource
        var parts: [String] = []
        if let voice = store.rig.voiceModSource, voice != network {
            parts.append("voice from \(profile.modSourceName(voice))")
        }
        if let data = store.rig.dataModSource, data != network {
            parts.append("data from \(profile.modSourceName(data))")
        }
        guard !parts.isEmpty else { return nil }
        return "Radio takes transmit audio " + parts.joined(separator: ", ") + ", not \(profile.networkAudioName)."
    }

    private func meterText(_ title: String, _ value: String?, warn: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            Text(value ?? "—")
                .monospacedDigit()
                .foregroundStyle(warn ? Color.red : Color.primary)
                .frame(minWidth: 44, alignment: .leading)
        }
    }
}

/// Hold to talk (or press to latch). Red while transmitting.
struct PTTButton: View {
    @ObservedObject var store: RadioStore
    @State private var pressing = false

    private var enabled: Bool { store.transmitEnabled && store.rig.isConnected }

    var body: some View {
        Text(store.rig.transmitting ? "TX" : "PTT")
            .font(.headline.monospaced())
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .frame(width: 72, height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(store.rig.transmitting ? Color.red : Color.gray.opacity(enabled ? 0.5 : 0.2))
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard enabled, !pressing else { return }
                        pressing = true
                        Task { @MainActor in store.pttPressed() }
                    }
                    .onEnded { _ in
                        guard pressing else { return }
                        pressing = false
                        Task { @MainActor in store.pttReleased() }
                    }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(store.rig.transmitting ? "Transmitting" : "Push to talk"))
    }
}
