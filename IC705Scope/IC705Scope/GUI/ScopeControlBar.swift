// GUI LAYER
// Scope settings on the radio (mode, span, reference level, speed) and the
// waterfall's look in the app (floor, contrast, colours).

import SwiftUI

struct ScopeControlBar: View {
    @ObservedObject var store: RadioStore
    @ObservedObject var scope: ScopeModel

    var body: some View {
        // One row when there is room, otherwise radio settings above waterfall settings.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                radioSettings
                Divider().frame(height: 22)
                waterfallSettings
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 16) { radioSettings; Spacer(minLength: 0) }
                HStack(spacing: 16) { waterfallSettings; Spacer(minLength: 0) }
            }
        }
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    // MARK: Settings on the radio

    private var radioSettings: some View {
        HStack(spacing: 14) {
            Picker("Scope mode", selection: modeBinding) {
                ForEach(ScopeMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(Optional(mode))
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .disabled(store.rig.scope.mode == nil)
            .fixedSize()

            Picker("Span", selection: spanBinding) {
                ForEach(store.profile.scopeHalfSpans, id: \.self) { hz in
                    Text("±\(Self.spanLabel(hz))").tag(Optional(hz))
                }
            }
            .pickerStyle(.menu)
            .frame(width: 130)                 // fixed, so changing span never re-lays out the bar
            .disabled(!isCentreMode || store.rig.scope.halfSpanHz == nil)
            .help("Span (centre modes only)")

            HStack(spacing: 4) {
                Text("Ref").foregroundStyle(.secondary)
                Stepper(value: refBinding, in: store.profile.scopeRefRange, step: store.profile.scopeRefStep) {
                    Text(String(format: "%+.1f dB", store.rig.scope.refDB ?? 0))
                        .monospacedDigit()
                        .frame(width: 70, alignment: .trailing)
                }
                .fixedSize()
            }

            Picker("Speed", selection: speedBinding) {
                ForEach(ScopeSpeed.allCases, id: \.self) { speed in
                    Text(speed.label).tag(Optional(speed))
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .disabled(store.rig.scope.speed == nil)
            .fixedSize()
        }
        .disabled(!store.rig.isConnected)
    }

    // MARK: Waterfall look (app only)

    private var waterfallSettings: some View {
        HStack(spacing: 10) {
            Button {
                scope.togglePause()
            } label: {
                Label(scope.paused ? "Resume" : "Pause",
                      systemImage: scope.paused ? "play.fill" : "pause.fill")
                    .frame(width: 80)
            }
            .buttonStyle(.bordered)
            .tint(scope.paused ? .orange : nil)
            .help("Freeze the spectrum and waterfall")
            Text("Floor").foregroundStyle(.secondary)
            Slider(value: $scope.floor, in: 0...0.8)
                .frame(width: 90)
            Text("Contrast").foregroundStyle(.secondary)
            Slider(value: contrastBinding, in: 0...1)
                .frame(width: 90)
            Picker("Colours", selection: $scope.paletteName) {
                ForEach(WaterfallPalette.all.map { $0.name }, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
        }
    }

    // MARK: Bindings

    private var isCentreMode: Bool {
        let mode = store.rig.scope.mode
        return mode == nil || mode == .center || mode == .scrollCenter
    }

    // Pickers never get a nil selection (SwiftUI logs a warning on every redraw): until the
    // radio reports a value the first item is shown, the picker is disabled, and nothing is sent.
    private var modeBinding: Binding<ScopeMode?> {
        Binding(get: { store.rig.scope.mode ?? .center },
                set: { newValue in
                    guard let mode = newValue, let current = store.rig.scope.mode, mode != current else { return }
                    store.setScopeMode(mode)
                })
    }

    private var spanBinding: Binding<Int?> {
        Binding(get: { Self.nearest(store.rig.scope.halfSpanHz, in: store.profile.scopeHalfSpans)
                        ?? store.profile.scopeHalfSpans.first },
                set: { newValue in
                    guard let hz = newValue,
                          let shown = Self.nearest(store.rig.scope.halfSpanHz, in: store.profile.scopeHalfSpans),
                          hz != shown else { return }
                    store.setScopeSpan(hz)
                })
    }

    private var refBinding: Binding<Double> {
        Binding(get: { store.rig.scope.refDB ?? 0 },
                set: { if $0 != (store.rig.scope.refDB ?? 0) { store.setScopeRef($0) } })
    }

    private var speedBinding: Binding<ScopeSpeed?> {
        Binding(get: { store.rig.scope.speed ?? .mid },
                set: { newValue in
                    guard let speed = newValue, let current = store.rig.scope.speed, speed != current else { return }
                    store.setScopeSpeed(speed)
                })
    }

    /// Contrast 0...1 maps to a colour range of 100% ... 20% of full scale.
    private var contrastBinding: Binding<Double> {
        Binding(get: { min(max((1 - scope.range) / 0.8, 0), 1) },
                set: { newValue in
                    let range = 1 - 0.8 * min(max(newValue, 0), 1)
                    if abs(range - scope.range) > 0.0001 { scope.range = range }
                })
    }

    /// The listed span closest to the radio's, so the menu always shows one of its items.
    static func nearest(_ hz: Int?, in spans: [Int]) -> Int? {
        guard let hz else { return nil }
        return spans.min { abs($0 - hz) < abs($1 - hz) }
    }

    static func spanLabel(_ hz: Int) -> String {
        if hz % 1_000 == 0 { return "\(hz / 1_000) kHz" }
        return String(format: "%.1f kHz", Double(hz) / 1_000)
    }
}

extension ScopeMode {
    var label: String {
        switch self {
        case .center: return "Centre"
        case .fixed: return "Fixed"
        case .scrollCenter: return "Scroll-C"
        case .scrollFixed: return "Scroll-F"
        }
    }
}

extension ScopeSpeed {
    var label: String {
        switch self {
        case .fast: return "Fast"
        case .mid: return "Mid"
        case .slow: return "Slow"
        }
    }
}
