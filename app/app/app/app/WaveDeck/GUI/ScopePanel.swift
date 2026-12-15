// GUI LAYER
// Spectrum trace, waterfall and band-edge labels, all driven by ScopeModel.
// Tap anywhere on the spectrum or waterfall to tune there; the red line marks
// the frequency the radio is tuned to.

import SwiftUI

struct ScopePanel: View {
    @ObservedObject var scope: ScopeModel
    let tunedHz: Int?
    var tapStepHz = 100                    // tapped frequencies are rounded to this
    let onTune: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    // 110 points, or less when the panel is short (iPad in landscape), so the
                    // waterfall keeps most of the height.
                    SpectrumView(values: scope.spectrum, maxAmplitude: scope.maxAmplitude, floor: scope.floor)
                        .overlay(FrequencyGrid(lowerHz: scope.lowerEdgeHz, upperHz: scope.upperEdgeHz))
                        .frame(height: min(110, max(60, geometry.size.height * 0.3)))
                    Divider()
                    WaterfallView(image: scope.waterfall)
                }
                .overlay(alignment: .leading) {
                    if let x = markerX(width: geometry.size.width) {
                        Rectangle()
                            .fill(Color.red.opacity(0.8))
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                            .offset(x: x)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if scope.paused {
                        // Tap to resume.
                        Button { scope.togglePause() } label: {
                            Label("PAUSED", systemImage: "pause.fill")
                                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.orange, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("Resume the display")
                        .padding(8)
                    } else if !scope.showSettings {
                        // The Pause button is in the hidden settings row: offer it here instead.
                        Button { scope.togglePause() } label: {
                            Image(systemName: "pause.fill")
                                .font(.footnote.weight(.semibold))
                                .padding(6)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Freeze the spectrum and waterfall")
                        .padding(8)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    if let hz = frequency(atX: location.x, width: geometry.size.width) {
                        onTune(hz)
                    }
                }
            }
            FrequencyScale(lowerHz: scope.lowerEdgeHz,
                           upperHz: scope.upperEdgeHz,
                           outOfRange: scope.outOfRange)
        }
    }

    /// Horizontal position of the tuned frequency, if it is on screen.
    private func markerX(width: CGFloat) -> CGFloat? {
        guard let hz = tunedHz, scope.upperEdgeHz > scope.lowerEdgeHz,
              hz >= scope.lowerEdgeHz, hz <= scope.upperEdgeHz else { return nil }
        let fraction = Double(hz - scope.lowerEdgeHz) / Double(scope.upperEdgeHz - scope.lowerEdgeHz)
        return CGFloat(fraction) * width
    }

    /// Frequency under horizontal position `x`, rounded to tapStepHz.
    private func frequency(atX x: CGFloat, width: CGFloat) -> Int? {
        guard width > 0, scope.upperEdgeHz > scope.lowerEdgeHz else { return nil }
        let fraction = min(max(Double(x / width), 0), 1)
        let hz = scope.lowerEdgeHz + Int(Double(scope.upperEdgeHz - scope.lowerEdgeHz) * fraction)
        return (hz + tapStepHz / 2) / tapStepHz * tapStepHz
    }
}
