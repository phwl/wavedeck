// GUI LAYER
// Display state for the band scope: latest trace, waterfall image, band edges,
// and the waterfall's look (contrast and colours, remembered between launches).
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

    /// Levels below this fraction of full scale are drawn black in the waterfall and sit at the
    /// bottom of the spectrum, whose height then spans the rest (hides the noise floor).
    @Published var floor: Double {
        didSet { Stored.set(floor, "waterfallFloor") }
    }
    /// Fraction of full scale spread across the colours; smaller = more contrast.
    @Published var range: Double {
        didSet { Stored.set(range, "waterfallRange") }
    }
    @Published var paletteName: String {
        didSet {
            Stored.set(paletteName, "waterfallPalette")
            renderer.palette = WaterfallPalette.named(paletteName)
        }
    }

    /// While true the spectrum and waterfall stay frozen; new sweeps are dropped.
    /// The radio, audio and tap-to-tune carry on as normal.
    @Published var paused = false

    /// The row of scope settings is shown (hidden: more height for the waterfall). Kept between launches.
    @Published var showSettings: Bool {
        didSet { Stored.set(showSettings, "scopeSettingsShown") }
    }

    /// Full scale of the radio's scope values (from the radio profile; 160 on the IC-705).
    var maxAmplitude: Int
    private let renderer: WaterfallRenderer

    init(maxAmplitude: Int, waterfallRows: Int = 300) {
        let name = Stored.value("waterfallPalette", default: "Classic")
        self.maxAmplitude = maxAmplitude
        self.floor = Stored.value("waterfallFloor", default: 0.0)
        self.range = Stored.value("waterfallRange", default: 1.0)
        self.paletteName = name
        self.showSettings = Stored.value("scopeSettingsShown", default: true)
        self.renderer = WaterfallRenderer(rows: waterfallRows, palette: WaterfallPalette.named(name))
    }

    func togglePause() { paused.toggle() }

    func show(_ sweep: ScopeSweep) {
        guard !paused else { return }
        spectrum = sweep.pixels
        waterfall = renderer.add(sweep.pixels, maxAmplitude: maxAmplitude, floor: floor, range: range)
        lowerEdgeHz = sweep.lowerEdgeHz
        upperEdgeHz = sweep.upperEdgeHz
        outOfRange = sweep.outOfRange
    }
}
