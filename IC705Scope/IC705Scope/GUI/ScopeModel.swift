// GUI LAYER
// Display state for the band scope: latest trace, waterfall image and band edges.
// Kept apart from RadioStore because it updates many times a second.

import CoreGraphics
import SwiftUI

@MainActor
final class ScopeModel: ObservableObject {

    @Published private(set) var spectrum: [UInt8] = []
    @Published private(set) var waterfall: CGImage?
    @Published private(set) var lowerEdgeHz = 0
    @Published private(set) var upperEdgeHz = 0
    @Published private(set) var outOfRange = false

    let maxAmplitude: Int
    private let renderer: WaterfallRenderer

    init(maxAmplitude: Int, waterfallRows: Int = 300, palette: [UInt32] = WaterfallPalette.classic) {
        self.maxAmplitude = maxAmplitude
        self.renderer = WaterfallRenderer(rows: waterfallRows, palette: palette)
    }

    func show(_ sweep: ScopeSweep) {
        spectrum = sweep.pixels
        waterfall = renderer.add(sweep.pixels, maxAmplitude: maxAmplitude)
        lowerEdgeHz = sweep.lowerEdgeHz
        upperEdgeHz = sweep.upperEdgeHz
        outOfRange = sweep.outOfRange
    }
}
