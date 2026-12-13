// GUI LAYER
// Spectrum trace, waterfall and band-edge labels, all driven by ScopeModel.

import SwiftUI

struct ScopePanel: View {
    @ObservedObject var scope: ScopeModel

    var body: some View {
        VStack(spacing: 0) {
            SpectrumView(values: scope.spectrum, maxAmplitude: scope.maxAmplitude)
                .frame(height: 160)
            Divider()
            WaterfallView(image: scope.waterfall)
            FrequencyScale(lowerHz: scope.lowerEdgeHz,
                           upperHz: scope.upperEdgeHz,
                           outOfRange: scope.outOfRange)
        }
    }
}
