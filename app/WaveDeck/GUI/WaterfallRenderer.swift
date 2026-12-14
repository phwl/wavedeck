// GUI LAYER
// Keeps a scrolling bitmap: newest sweep on the top row, older rows move down.
// Change the colours in WaterfallPalette.

import CoreGraphics
import Foundation

final class WaterfallRenderer {
    let rows: Int
    private(set) var width = 0
    private var pixels: [UInt32] = []
    var palette: [UInt32]
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

    init(rows: Int = 300, palette: [UInt32] = WaterfallPalette.classic) {
        self.rows = rows
        self.palette = palette
    }

    /// Adds one sweep (amplitudes 0...maxAmplitude) and returns the updated image.
    /// `floor` and `range` (fractions of maxAmplitude) set the contrast: levels below
    /// floor are black, levels above floor + range get the brightest colour.
    func add(_ line: [UInt8], maxAmplitude: Int, floor: Double = 0, range: Double = 1) -> CGImage? {
        guard !line.isEmpty else { return nil }
        if line.count != width {
            width = line.count
            pixels = [UInt32](repeating: palette[0], count: width * rows)
        }
        let w = width
        let h = rows
        let pal = palette
        let top = Double(max(1, maxAmplitude))
        let low = floor * top
        let scale = Double(pal.count - 1) / max(1, range * top)

        pixels.withUnsafeMutableBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            memmove(base + w, base, (h - 1) * w * MemoryLayout<UInt32>.stride)   // scroll down
            for x in 0..<w {
                let level = (Double(line[x]) - low) * scale
                base[x] = pal[min(pal.count - 1, max(0, Int(level)))]            // new top row
            }
        }
        return makeImage()
    }

    private func makeImage() -> CGImage? {
        let data = pixels.withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        return CGImage(width: width, height: rows,
                       bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: colorSpace, bitmapInfo: info, provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// 256-entry colour tables for the waterfall.
enum WaterfallPalette {

    /// Black -> blue -> cyan -> yellow -> red -> white.
    static let classic = make(stops: [
        (0.00, 0, 0, 0),
        (0.20, 0, 0, 140),
        (0.40, 0, 150, 255),
        (0.60, 255, 255, 0),
        (0.80, 255, 0, 0),
        (1.00, 255, 255, 255)
    ])

    /// Black -> white.
    static let grey = make(stops: [(0.0, 0, 0, 0), (1.0, 255, 255, 255)])

    /// Black -> red -> yellow -> white.
    static let heat = make(stops: [(0.0, 0, 0, 0), (0.35, 160, 0, 0), (0.7, 255, 200, 0), (1.0, 255, 255, 255)])

    /// Black -> navy -> cyan -> white.
    static let ocean = make(stops: [(0.0, 0, 0, 0), (0.4, 0, 40, 160), (0.75, 0, 220, 255), (1.0, 255, 255, 255)])

    /// Names shown in the GUI, in order.
    static let all: [(name: String, colors: [UInt32])] = [
        ("Classic", classic), ("Heat", heat), ("Ocean", ocean), ("Grey", grey)
    ]

    static func named(_ name: String) -> [UInt32] {
        all.first { $0.name == name }?.colors ?? classic
    }

    /// Builds a palette by blending between (position 0...1, red, green, blue) stops.
    static func make(stops: [(Double, Double, Double, Double)]) -> [UInt32] {
        (0..<256).map { (i: Int) -> UInt32 in
            let t = Double(i) / 255
            var k = 0
            while k < stops.count - 2 && t > stops[k + 1].0 { k += 1 }
            let a = stops[k]
            let b = stops[k + 1]
            let f = (t - a.0) / (b.0 - a.0)
            let r = UInt32(a.1 + (b.1 - a.1) * f)
            let g = UInt32(a.2 + (b.2 - a.2) * f)
            let bl = UInt32(a.3 + (b.3 - a.3) * f)
            return r | (g << 8) | (bl << 16) | (0xFF << 24)   // memory order R, G, B, X
        }
    }
}
