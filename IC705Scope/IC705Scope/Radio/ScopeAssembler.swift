// RADIO CONTROL LAYER
// Joins scope parts into complete sweeps.

import Foundation

/// One complete scope sweep.
struct ScopeSweep: Sendable {
    let pixels: [UInt8]
    let lowerEdgeHz: Int
    let upperEdgeHz: Int
    let mode: ScopeMode
    let outOfRange: Bool
}

/// Over the network the IC-705 sends each sweep as part 1 of 1. Over USB it
/// arrives as a header-only part 1 followed by parts 2...11 of pixels.
final class ScopeAssembler {
    private var header: ScopeWavePart.Header?
    private var pixels: [UInt8] = []

    /// Returns a sweep when one is complete.
    func add(_ part: ScopeWavePart) -> ScopeSweep? {
        if part.part == 1 {
            header = part.header
            pixels = part.pixels
        } else {
            guard header != nil else { return nil }   // joined mid-sweep: wait for part 1
            pixels.append(contentsOf: part.pixels)
        }

        let complete = part.part >= part.parts || (part.part == 1 && !part.pixels.isEmpty)
        guard complete, let h = header, !pixels.isEmpty else { return nil }
        header = nil
        return ScopeSweep(pixels: pixels, lowerEdgeHz: h.lowerEdgeHz, upperEdgeHz: h.upperEdgeHz,
                          mode: h.mode, outOfRange: h.outOfRange)
    }
}
