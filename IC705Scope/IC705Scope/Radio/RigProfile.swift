// RADIO CONTROL LAYER
// Facts about one radio model, kept out of the code so another Icom rig
// (IC-7300, IC-9700, …) only needs a new profile. Values from wfview's rigs/IC-705.rig.

import Foundation

struct RigProfile: Sendable {
    let modelName: String
    let defaultCIVAddress: UInt8      // used if the link does not report one
    let controllerAddress: UInt8      // our own CI-V address
    let modes: [OperatingMode]
    let scopeMaxAmplitude: Int
    let scopePoints: Int
    let tuningSteps: [Int]            // Hz, offered by the GUI
    let pollInterval: Double          // seconds between frequency/mode reads
    let commandTimeout: Double        // seconds to wait for a reply before moving on

    static let ic705 = RigProfile(
        modelName: "IC-705",
        defaultCIVAddress: 0xA4,
        controllerAddress: 0xE0,
        modes: [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv],
        scopeMaxAmplitude: 160,
        scopePoints: 475,
        tuningSteps: [100, 1_000, 10_000],
        pollInterval: 1.0,
        commandTimeout: 0.5)
}
