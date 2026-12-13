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

    /// Levels below this fraction of full scale are drawn black (hides the noise floor).
    @Published var floor: Double {
        didSet { UserDefaults.standard.set(floor, forKey: "waterfallFloor") }
    }
    /// Fraction of full scale spread across the colours; smaller = more contrast.
    @Published var range: Double {
        didSet { UserDefaults.standard.set(range, forKey: "waterfallRange") }
    }
    @Published var paletteName: String {
        didSet {
            UserDefaults.standard.set(paletteName, forKey: "waterfallPalette")
            renderer.palette = WaterfallPalette.named(paletteName)
        }
    }

    let maxAmplitude: Int
    private let renderer: WaterfallRenderer

    init(maxAmplitude: Int, waterfallRows: Int = 300) {
        let defaults = UserDefaults.standard
        let name = defaults.string(forKey: "waterfallPalette") ?? "Classic"
        self.maxAmplitude = maxAmplitude
        self.floor = defaults.object(forKey: "waterfallFloor") as? Double ?? 0
        self.range = defaults.object(forKey: "waterfallRange") as? Double ?? 1
        self.paletteName = name
        self.renderer = WaterfallRenderer(rows: waterfallRows, palette: WaterfallPalette.named(name))
    }

    func show(_ sweep: ScopeSweep) {
        spectrum = sweep.pixels
        waterfall = renderer.add(sweep.pixels, maxAmplitude: maxAmplitude, floor: floor, range: range)
        lowerEdgeHz = sweep.lowerEdgeHz
        upperEdgeHz = sweep.upperEdgeHz
        outOfRange = sweep.outOfRange
    }
}
