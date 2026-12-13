// GUI LAYER
// Level of the microphone audio being sent, shown beside the MIC slider while transmitting.
// The bar spans -40 to 0 dBFS: green below -9 dBFS, yellow up to the limiter, red while the
// limiter is turning peaks down (MIC is then set too high).

import SwiftUI

@MainActor
final class TransmitMeter: ObservableObject {
    /// Peak of the latest audio, 0...1 (1 = full scale), falling back gently between blocks.
    @Published private(set) var peak: Double = 0

    func show(_ samples: [Float]) {
        let blockPeak = Double(samples.reduce(Float(0)) { max($0, abs($1)) })
        peak = max(blockPeak, peak * 0.6)
    }

    func reset() { peak = 0 }
}

struct TransmitLevelBar: View {
    @ObservedObject var meter: TransmitMeter

    /// The limiter in MicrophoneCapture holds peaks at about -3 dBFS.
    private static let limitingDB = -3.5

    var body: some View {
        let db = meter.peak > 0 ? 20 * log10(meter.peak) : -60
        let fraction = min(1, max(0, (db + 40) / 40))
        let limiting = db > Self.limitingDB
        let colour: Color = limiting ? .red : (db > -9 ? .yellow : .green)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.25))
                Capsule().fill(colour).frame(width: geo.size.width * fraction)
            }
        }
        .frame(width: 60, height: 6)
        .help(limiting ? "Limiting: turn MIC down a little" : "Transmit audio level")
        .accessibilityLabel("Transmit audio level")
    }
}
