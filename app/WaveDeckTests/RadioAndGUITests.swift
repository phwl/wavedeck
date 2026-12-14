// Tests for radio-control and GUI helpers that need no radio: tuning steps,
// meter scales, axis ticks, frequency digits and keyboard bindings.

import SwiftUI
import XCTest
@testable import WaveDeck

final class RadioAndGUITests: XCTestCase {

    func testSnappedTuning() {
        XCTAssertEqual(RadioController.snappedFrequency(from: 14_074_350, steps: 1, stepHz: 1_000), 14_075_000)
        XCTAssertEqual(RadioController.snappedFrequency(from: 14_074_350, steps: -1, stepHz: 1_000), 14_074_000)
        XCTAssertEqual(RadioController.snappedFrequency(from: 14_075_000, steps: -1, stepHz: 1_000), 14_074_000)
        XCTAssertEqual(RadioController.snappedFrequency(from: 14_074_350, steps: 3, stepHz: 100), 14_074_600)
        XCTAssertEqual(RadioController.snappedFrequency(from: 14_074_350, steps: -2, stepHz: 1_000), 14_073_000)
        XCTAssertEqual(RadioController.snappedFrequency(from: 500, steps: -3, stepHz: 1_000), 1_000, "never below one step")
    }

    func testCycledWrapsRound() {
        let items = [1, 2, 3]
        XCTAssertEqual(items.cycled(after: 1), 2)
        XCTAssertEqual(items.cycled(after: 3), 1, "wraps to the start")
        XCTAssertEqual(items.cycled(after: 1, by: -1), 3, "wraps to the end going back")
        XCTAssertEqual(items.cycled(after: nil), 1, "unknown: first item")
        XCTAssertEqual(items.cycled(after: 9, by: -1), 3, "not listed, going back: last item")
        XCTAssertNil([Int]().cycled(after: 1))
    }

    func testSMeterScale() {
        let scale = RigProfile.ic705.sMeterScale
        XCTAssertEqual(SMeter(raw: 120, scale: scale).label, "S9")
        XCTAssertEqual(SMeter(raw: 90, scale: scale).label, "S7")
        XCTAssertEqual(SMeter(raw: 158, scale: scale).label, "S9+20")
        XCTAssertEqual(scale.raw(forValue: 0), 120, accuracy: 0.01)
    }

    func testTransmitMeterScales() {
        XCTAssertEqual(RigProfile.ic705.powerScale.value(forRaw: 213), 10, accuracy: 0.01)
        XCTAssertEqual(RigProfile.ic705.swrScale.value(forRaw: 80), 2, accuracy: 0.01)
    }

    func testFrequencyTicks() {
        let ticks = FrequencyTicks.ticks(lowerHz: 7_000_000, upperHz: 7_300_000, width: 1100)
        XCTAssertEqual(ticks.map(\.label), ["7.000", "7.050", "7.100", "7.150", "7.200", "7.250", "7.300"])
        XCTAssertEqual(FrequencyTicks.niceStep(span: 10_000, maxCount: 13), 1_000)
    }

    @MainActor
    func testFrequencyDigits() {
        let glyphs = FrequencyDisplay.characters(for: 14_074_000)
        XCTAssertEqual(glyphs.map(\.text).joined(), "14.074 000")
        XCTAssertEqual(glyphs.first?.placeHz, 10_000_000)
        XCTAssertEqual(glyphs.last?.placeHz, 1)
        XCTAssertEqual(FrequencyDisplay.highestPlace(for: 7_100_000), 1_000_000)
    }

    func testSpectrumHeightFromFloor() {
        XCTAssertEqual(SpectrumView.height(0.5, floor: 0), 0.5, accuracy: 1e-9)
        XCTAssertEqual(SpectrumView.height(0.2, floor: 0.2), 0, accuracy: 1e-9)    // floor at the bottom
        XCTAssertEqual(SpectrumView.height(0.6, floor: 0.2), 0.5, accuracy: 1e-9)   // halfway up the rest
        XCTAssertEqual(SpectrumView.height(0.1, floor: 0.2), 0, accuracy: 1e-9)     // below the floor
        XCTAssertEqual(SpectrumView.height(1.2, floor: 0.2), 1, accuracy: 1e-9)
    }

    /// The IC-705 has P.AMP1 and P.AMP2 on HF and 6 m but a single preamp on 2 m and 70 cm.
    func testPreampLevelsDependOnBand() {
        let p = RigProfile.ic705
        XCTAssertEqual(p.preampLevels(atHz: 14_074_000), [0, 1, 2])
        XCTAssertEqual(p.preampLevels(atHz: 50_313_000), [0, 1, 2])
        XCTAssertEqual(p.preampLevels(atHz: 145_175_000), [0, 1])
        XCTAssertEqual(p.preampLevels(atHz: 439_000_000), [0, 1])
        XCTAssertEqual(p.preampLevels(atHz: nil), [0, 1, 2])
    }

    func testFilterWidths() {
        let p = RigProfile.ic705
        XCTAssertEqual(p.filterWidthHz(1, mode: .fm, dataMode: false), 15_000)
        XCTAssertEqual(p.filterWidthHz(3, mode: .fm, dataMode: true), 7_000)       // FM-D as FM
        XCTAssertEqual(p.filterWidthHz(2, mode: .usb, dataMode: false), 2_400)
        XCTAssertEqual(p.filterWidthHz(1, mode: .usb, dataMode: true), 1_200)      // USB-D
        XCTAssertNil(p.filterWidthHz(4, mode: .fm, dataMode: false))
        XCTAssertNil(p.filterWidthHz(1, mode: nil, dataMode: false))
        XCTAssertEqual(FilterWidthPicker.widthText(15_000), "15 kHz")
        XCTAssertEqual(FilterWidthPicker.widthText(2_400), "2.4 kHz")
        XCTAssertEqual(FilterWidthPicker.widthText(500), "500 Hz")
    }

    func testKeyBindingLabels() throws {
        XCTAssertEqual(KeyBinding(.upArrow, .shift).label, "⇧↑")
        XCTAssertEqual(KeyBinding("k", .command).label, "⌘k")
        XCTAssertEqual(KeyBinding(.space).label, "Space")
        // Letters are case-sensitive and shown as typed; Shift is carried by the case.
        XCTAssertEqual(KeyBinding("m").label, "m")
        XCTAssertEqual(KeyBinding("M").label, "M")
        XCTAssertNotEqual(KeyBinding("M"), KeyBinding("m"))
        XCTAssertEqual(KeyBinding("m", .shift), KeyBinding("M"))
        XCTAssertEqual(KeyBinding("K", [.command, .shift]).label, "⌘K")
        // Bindings saved by earlier versions (lower case plus Shift) load as the capital letter.
        let json = #"{"key":"r","modifiers":"# + String(EventModifiers.shift.rawValue) + "}"
        let old = try JSONDecoder().decode(KeyBinding.self, from: Data(json.utf8))
        XCTAssertEqual(old.normalized, KeyBinding("R"))
    }
}
