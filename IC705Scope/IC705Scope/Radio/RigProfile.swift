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
    let filters: [Int]                // filter numbers offered (FIL1...FIL3)
    let defaultTuningStep: Int        // Hz, until the user picks a digit

    // Scope
    let scopeMaxAmplitude: Int
    let scopePoints: Int
    let scopeHalfSpans: [Int]         // Hz, centre-mode spans (±2.5 kHz ... ±500 kHz)
    let scopeRefRange: ClosedRange<Double>   // dB
    let scopeRefStep: Double          // dB

    // Meters
    let sMeterScale: MeterScale       // raw -> dB over S9
    let powerScale: MeterScale        // raw -> watts
    let swrScale: MeterScale          // raw -> SWR ratio
    let alcScale: MeterScale          // raw -> ALC zone (0...2, red above 1)

    // Transmit
    let maxTransmitSeconds: Double    // PTT is released automatically after this

    // Timing
    let pollInterval: Double          // seconds between frequency/mode/level reads
    let meterInterval: Double         // seconds between meter reads
    let commandTimeout: Double        // seconds to wait for a reply before moving on

    static let ic705 = RigProfile(
        modelName: "IC-705",
        defaultCIVAddress: 0xA4,
        controllerAddress: 0xE0,
        modes: [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv],
        bands: Band.ic705,
        filters: [1, 2, 3],
        defaultTuningStep: 1_000,
        scopeMaxAmplitude: 160,
        scopePoints: 475,
        scopeHalfSpans: [2_500, 5_000, 10_000, 25_000, 50_000, 100_000, 250_000, 500_000],
        scopeRefRange: -20...20,
        scopeRefStep: 0.5,
        sMeterScale: MeterScale(points: [(0, -54), (10, -48), (30, -36), (60, -24), (90, -12), (120, 0), (241, 64)]),
        powerScale: MeterScale(points: [(0, 0), (21, 0.5), (43, 1), (65, 1.5), (83, 2), (95, 2.5), (105, 3),
                                        (114, 3.5), (124, 4), (143, 5), (183, 7.5), (213, 10), (255, 12)]),
        swrScale: MeterScale(points: [(0, 1), (48, 1.5), (80, 2), (120, 3), (240, 6)]),
        alcScale: MeterScale(points: [(0, 0), (120, 1), (255, 2)]),
        maxTransmitSeconds: 180,
        pollInterval: 1.0,
        meterInterval: 0.25,
        commandTimeout: 0.5)

    /// The band that contains `hz`, if any.
    func band(containing hz: Int) -> Band? {
        bands.first { $0.contains(hz) }
    }
}
