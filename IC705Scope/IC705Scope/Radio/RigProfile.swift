// RADIO CONTROL LAYER
// Facts about one radio model, kept out of the code so another Icom rig
// (IC-7300, IC-9700, …) only needs a new profile. Values from wfview's rigs/IC-705.rig.

import Foundation

struct RigProfile: Sendable {
    let modelName: String
    let defaultCIVAddress: UInt8      // used if the link does not report one
    let controllerAddress: UInt8      // our own CI-V address
    let modes: [OperatingMode]
    let bands: [Band]
    let scopeMaxAmplitude: Int
    let scopePoints: Int
    let defaultTuningStep: Int        // Hz, until the user picks a digit
    let filters: [Int]                // filter numbers offered (FIL1...FIL3)
    let sMeterCalibration: SMeter.Calibration
    let sMeterMaxRaw: Int             // raw value at the top of the meter scale
    let pollInterval: Double          // seconds between frequency/mode/level reads
    let meterInterval: Double         // seconds between S-meter reads
    let commandTimeout: Double        // seconds to wait for a reply before moving on

    static let ic705 = RigProfile(
        modelName: "IC-705",
        defaultCIVAddress: 0xA4,
        controllerAddress: 0xE0,
        modes: [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv],
        bands: Band.ic705,
        scopeMaxAmplitude: 160,
        scopePoints: 475,
        defaultTuningStep: 1_000,
        filters: [1, 2, 3],
        sMeterCalibration: [(0, -54), (10, -48), (30, -36), (60, -24), (90, -12), (120, 0), (241, 64)],
        sMeterMaxRaw: 241,
        pollInterval: 1.0,
        meterInterval: 0.25,
        commandTimeout: 0.5)

    /// The band that contains `hz`, if any.
    func band(containing hz: Int) -> Band? {
        bands.first { $0.contains(hz) }
    }
}
