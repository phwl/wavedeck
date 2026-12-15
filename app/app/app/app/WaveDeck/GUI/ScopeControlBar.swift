// GUI LAYER
// Scope settings on the radio (mode, span, reference level, speed) and the
// waterfall's look in the app (floor, contrast, colours).

import SwiftUI

struct ScopeControlBar: View {
    @ObservedObject var store: RadioStore
    @ObservedObject var scope: ScopeModel
    @Environment(\.narrowLayout) private var narrow

    var body: some View {
        if scope.showSettings { settings }
    }

    /// As many lines as the width needs (FlowRow); in a narrow window the mode and speed are
    /// menus rather than rows of segments, which saves about 300 points. Hidden with the
    /// scope-settings button of the connection bar, to give the waterfall more height.
    private var settings: some View {
        FlowRow(spacing: 14, lineSpacing: 4) {
            modePicker
            spanPicker
            refStepper
            speedPicker
            pauseButton
            sliderGroup("Floor", value: $scope.floor, in: 0...0.8)
            sliderGroup("Contrast", value: contrastBinding, in: 0...1)
            coloursPicker
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 4)
    }

    // MARK: Settings on the radio

    @ViewBuilder
    private var modePicker: some View {
        let picker = Picker("Scope mode", selection: modeBinding) {
            ForEach(ScopeMode.allCases, id: \.self) { mode in
                Text(mode.label).tag(Optional(mode))
            }
        }
        .labelsHidden()
        .disabled(!store.rig.isConnected || store.rig.scope.mode == nil)
        .fixedSize()
        if narrow { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    private var spanPicker: some View {
        Picker("Span", selection: spanBinding) {
            ForEach(store.profile.scopeHalfSpans, id: \.self) { hz in
                Text("±\(Self.spanLabel(hz))").tag(Optional(hz))
            }
        }
        .pickerStyle(.menu)
        .frame(width: 130)                 // fixed, so changing span never re-lays out the bar
        .disabled(!store.rig.isConnected || !isCentreMode || store.rig.scope.halfSpanHz == nil)
        .help("Span (centre modes only)")
    }

    private var refStepper: some View {
        HStack(spacing: 4) {
            Text("Ref").foregroundStyle(.secondary)
            Stepper(value: refBinding, in: store.profile.scopeRefRange, step: store.profile.scopeRefStep) {
                Text(String(format: "%+.1f dB", store.rig.scope.refDB ?? 0))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 70, alignment: .trailing)
            }
            .fixedSize()
        }
        .disabled(!store.rig.isConnected)
    }

    @ViewBuilder
    private var speedPicker: some View {
        let picker = Picker("Speed", selection: speedBinding) {
            ForEach(ScopeSpeed.allCases, id: \.self) { speed in
                Text(speed.label).tag(Optional(speed))
            }
        }
        .labelsHidden()
        .disabled(!store.rig.isConnected || store.rig.scope.speed == nil)
        .fixedSize()
        if narrow { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    // MARK: Waterfall look (app only)

    private var pauseButton: some View {
        Button {
            scope.togglePause()
        } label: {
            Label(scope.paused ? "Resume" : "Pause",
                  systemImage: scope.paused ? "play.fill" : "pause.fill")
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 80)
        }
        .buttonStyle(.bordered)
        .tint(scope.paused ? .orange : nil)
        .help("Freeze the spectrum and waterfall")
    }

    private func sliderGroup(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(.secondary).lineLimit(1).fixedSize()
            Slider(value: value, in: range)
                .frame(width: 90)
        }
    }

    private var coloursPicker: some View {
        Picker("Colours", selection: $scope.paletteName) {
            ForEach(WaterfallPalette.all.map { $0.name }, id: \.self) { name in
                Text(name).tag(name)
            }
        }
        .pickerStyle(.menu)
        .fixedSize()
    }

    // MARK: Bindings

    private var isCentreMode: Bool {
        let mode = store.rig.scope.mode
        return mode == nil || mode == .center || mode == .scrollCenter
    }

    // Pickers of radio settings: see RadioChoice.swift.
    private var modeBinding: Binding<ScopeMode?> {
        radioChoice(store.rig.scope.mode, fallback: .center) { store.setScopeMode($0) }
    }

    /// Shows the listed span nearest the radio's, so the menu always has a matching item.
    private var spanBinding: Binding<Int?> {
        radioChoice(Self.nearest(store.rig.scope.halfSpanHz, in: store.profile.scopeHalfSpans),
                    fallback: store.profile.scopeHalfSpans.first) { store.setScopeSpan($0) }
    }

    private var refBinding: Binding<Double> {
        Binding(get: { store.rig.scope.refDB ?? 0 },
                set: { if $0 != (store.rig.scope.refDB ?? 0) { store.setScopeRef($0) } })
    }

    private var speedBinding: Binding<ScopeSpeed?> {
        radioChoice(store.rig.scope.speed, fallback: .mid) { store.setScopeSpeed($0) }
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
