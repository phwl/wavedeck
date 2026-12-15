// GUI LAYER
// Transmit: enable switch, PTT, RF power, mic gain, CW and AUDIO (CWControl). The power,
// SWR and ALC meters take the place of the S-meter while transmitting (TransmitMeters), as on
// the radio, and the supply voltage and current are under the radio's name (ConnectionBar).
// Transmit stays off until "TX" is switched on, so a stray key or tap cannot key the radio.

import SwiftUI

struct TransmitPanel: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        // As many lines as the width needs (FlowRow); each group stays together.
        FlowRow(spacing: 14, lineSpacing: 4) {
            keying
            LevelSlider(title: "PWR", value: store.levelBinding(.rfPower))
                .disabled(!store.rig.isConnected)
            HStack(spacing: 6) {
                LevelSlider(title: "MIC", value: $store.micGain, range: 0...2, full: 1, width: 100)
                TransmitLevelBar(meter: store.transmitMeter)
                    .opacity(store.rig.transmitting ? 1 : 0.3)
            }
            extras
            message
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 4)
    }

    /// TX enable, PTT and Latch: kept together on one line.
    private var keying: some View {
        HStack(spacing: 14) {
            Toggle("TX", isOn: $store.transmitEnabled)
                .fixedSize()
                .help("Allow transmitting from this app")

            PTTButton(store: store)

            Toggle("Latch", isOn: $store.pttToggles)
                .fixedSize()
                .controlSize(.small)
                .help("On: press once to transmit, again to stop. Off: hold to talk.")
        }
    }

    private var extras: some View {
        HStack(spacing: 6) {
            CWButton(store: store)
            TransmitAudioButton(store: store)
        }
        .font(.caption.weight(.semibold).monospaced())
        .disabled(!store.rig.isConnected)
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

/// Po, SWR and ALC, shown in place of the S-meter while transmitting.
struct TransmitMeters: View {
    let meters: RigState.TransmitMeters

    var body: some View {
        HStack(spacing: 12) {
            MeterReading(title: "Po", value: meters.powerWatts.map { String(format: "%.1f W", $0) })
            MeterReading(title: "SWR", value: meters.swr.map { String(format: "%.1f", $0) },
                         warn: (meters.swr ?? 1) >= 2)
            MeterReading(title: "ALC", value: meters.alc.map { String(format: "%.0f%%", min($0, 2) * 50) },
                         warn: (meters.alc ?? 0) > 1)
        }
    }
}

/// A meter as a label and a value, red when it warns. Never shortened.
struct MeterReading: View {
    let title: String
    let value: String?
    var warn = false

    var body: some View {
        HStack(spacing: 4) {
            Text(title).foregroundStyle(.secondary).lineLimit(1).fixedSize()
            Text(value ?? "—")
                .monospacedDigit()
                .foregroundStyle(warn ? Color.red : Color.primary)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 44, alignment: .leading)
        }
    }
}
