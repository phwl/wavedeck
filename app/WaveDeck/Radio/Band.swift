// RADIO CONTROL LAYER
// Amateur bands, and memory of the last frequency and mode used on each.

import Foundation

struct Band: Hashable, Sendable {
    let name: String
    let lowerHz: Int
    let upperHz: Int
    let defaultHz: Int                 // used the first time the band is chosen
    let defaultMode: OperatingMode
    /// Maximum output on this band, where the power meter reads a percentage of it (IC-9700).
    var maxPowerW: Double? = nil

    func contains(_ hz: Int) -> Bool {
        hz >= lowerHz && hz <= upperHz
    }
}

extension Band {
    /// The IC-705's amateur bands (HF, 6 m, 2 m, 70 cm). Edges are wide enough to cover
    /// most countries' allocations; check your own licence conditions.
    static let ic705: [Band] = [
        Band(name: "160m", lowerHz: 1_800_000, upperHz: 2_000_000, defaultHz: 1_840_000, defaultMode: .lsb),
        Band(name: "80m", lowerHz: 3_500_000, upperHz: 4_000_000, defaultHz: 3_600_000, defaultMode: .lsb),
        Band(name: "40m", lowerHz: 7_000_000, upperHz: 7_300_000, defaultHz: 7_100_000, defaultMode: .lsb),
        Band(name: "30m", lowerHz: 10_100_000, upperHz: 10_150_000, defaultHz: 10_120_000, defaultMode: .cw),
        Band(name: "20m", lowerHz: 14_000_000, upperHz: 14_350_000, defaultHz: 14_200_000, defaultMode: .usb),
        Band(name: "17m", lowerHz: 18_068_000, upperHz: 18_168_000, defaultHz: 18_130_000, defaultMode: .usb),
        Band(name: "15m", lowerHz: 21_000_000, upperHz: 21_450_000, defaultHz: 21_200_000, defaultMode: .usb),
        Band(name: "12m", lowerHz: 24_890_000, upperHz: 24_990_000, defaultHz: 24_940_000, defaultMode: .usb),
        Band(name: "10m", lowerHz: 28_000_000, upperHz: 29_700_000, defaultHz: 28_500_000, defaultMode: .usb),
        Band(name: "6m", lowerHz: 50_000_000, upperHz: 54_000_000, defaultHz: 50_150_000, defaultMode: .usb),
        Band(name: "2m", lowerHz: 144_000_000, upperHz: 148_000_000, defaultHz: 146_500_000, defaultMode: .fm),
        Band(name: "70cm", lowerHz: 420_000_000, upperHz: 450_000_000, defaultHz: 439_000_000, defaultMode: .fm)
    ]

    /// The IC-9700's bands (2 m, 70 cm, 23 cm), with its maximum power on each (100, 75, 10 W).
    static let ic9700: [Band] = [
        Band(name: "2m", lowerHz: 144_000_000, upperHz: 148_000_000, defaultHz: 146_500_000, defaultMode: .fm,
             maxPowerW: 100),
        Band(name: "70cm", lowerHz: 420_000_000, upperHz: 450_000_000, defaultHz: 439_000_000, defaultMode: .fm,
             maxPowerW: 75),
        Band(name: "23cm", lowerHz: 1_240_000_000, upperHz: 1_300_000_000, defaultHz: 1_296_200_000, defaultMode: .usb,
             maxPowerW: 10)
    ]
}

/// Remembers the last frequency and mode used on each band, between app launches.
struct BandMemory {
    private let defaults = UserDefaults.standard
    private let keyPrefix: String

    init(model: String) {
        keyPrefix = "bandMemory.\(model)."
    }

    func remember(_ band: Band, hz: Int, mode: OperatingMode?) {
        guard band.contains(hz) else { return }
        defaults.set(["hz": hz, "mode": Int(mode?.code ?? band.defaultMode.code)], forKey: keyPrefix + band.name)
    }

    func recall(_ band: Band) -> (hz: Int, mode: OperatingMode)? {
        guard let saved = defaults.dictionary(forKey: keyPrefix + band.name),
              let hz = saved["hz"] as? Int, band.contains(hz),
              let code = saved["mode"] as? Int else { return nil }
        return (hz, OperatingMode.from(code: UInt8(clamping: code)))
    }
}
