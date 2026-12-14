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
    /// Passband width of FIL1...FIL3 for each mode, in Hz (radio defaults; SSB, CW, RTTY and AM
    /// widths can be changed on the radio). `dataFilterWidthsHz` replaces SSB's in DATA mode.
    let filterWidthsHz: [OperatingMode: [Int]]
    let dataFilterWidthsHz: [Int]
    let defaultTuningStep: Int        // Hz, until the user picks a digit

    // Scope
    let scopeMaxAmplitude: Int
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

    // Receiver functions
    let preampLevels: [UInt8]         // values for CI-V 16 02 (0 = off) on HF and 6 m
    /// From this frequency up the radio has a single preamp (on or off): the IC-705 has P.AMP1
    /// and P.AMP2 on HF and 50 MHz but one preamp on 144 and 430 MHz (Basic Manual).
    let singlePreampFromHz: Int
    let attenuatorValue: UInt8        // CI-V 11 value when the attenuator is on (BCD dB)
    let ritStepHz: Int                // RIT − / + step
    let ritLimitHz: Int               // RIT offset range ±

    // Repeater
    let duplexOffsets: [Int]          // Hz, offered in the offset menu
    let ctcssTones: [Int]             // tone ×10, as the radio accepts them

    static let ic705 = RigProfile(
        modelName: "IC-705",
        defaultCIVAddress: 0xA4,
        controllerAddress: 0xE0,
        modes: [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv],
        bands: Band.ic705,
        filters: [1, 2, 3],
        // IC-705 Basic Manual, "Selecting the IF filter".
        filterWidthsHz: [.lsb: [3_000, 2_400, 1_800], .usb: [3_000, 2_400, 1_800],
                         .cw: [1_200, 500, 250], .cwReverse: [1_200, 500, 250],
                         .rtty: [2_400, 500, 250], .rttyReverse: [2_400, 500, 250],
                         .am: [9_000, 6_000, 3_000], .fm: [15_000, 10_000, 7_000],
                         .dv: [15_000, 10_000, 7_000], .wfm: [200_000, 200_000, 200_000]],
        dataFilterWidthsHz: [1_200, 500, 250],
        defaultTuningStep: 1_000,
        scopeMaxAmplitude: 160,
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
        commandTimeout: 0.5,
        preampLevels: [0, 1, 2],
        singlePreampFromHz: 100_000_000,
        attenuatorValue: 0x20,
        ritStepHz: 10,
        ritLimitHz: 9_999,
        duplexOffsets: [100_000, 500_000, 600_000, 1_000_000, 1_600_000, 5_000_000, 7_000_000, 7_600_000],
        // The IC-705's 48 CTCSS tones (from wfview rigs/IC-705.rig).
        ctcssTones: [670, 693, 719, 744, 770, 797, 825, 854, 885, 915, 948, 974, 1000, 1035, 1072,
                     1109, 1148, 1188, 1230, 1273, 1318, 1365, 1413, 1462, 1514, 1567, 1598, 1622,
                     1655, 1679, 1738, 1773, 1799, 1835, 1862, 1928, 1966, 1995, 2035, 2065, 2107,
                     2181, 2257, 2291, 2336, 2418, 2503, 2541])

    /// Passband width of `filter` (1...3) in `mode`, in Hz, if known. SSB in DATA mode
    /// (USB-D, LSB-D) uses the narrower data widths.
    func filterWidthHz(_ filter: Int, mode: OperatingMode?, dataMode: Bool) -> Int? {
        guard let mode, let widths = (dataMode && (mode == .usb || mode == .lsb)) ? dataFilterWidthsHz
                                                                                  : filterWidthsHz[mode],
              widths.indices.contains(filter - 1) else { return nil }
        return widths[filter - 1]
    }

    /// Preamp settings the radio offers at `hz`: OFF, P.AMP1, P.AMP2 on HF and 6 m, or just
    /// OFF and on above `singlePreampFromHz`.
    func preampLevels(atHz hz: Int?) -> [UInt8] {
        guard let hz, hz >= singlePreampFromHz else { return preampLevels }
        return Array(preampLevels.prefix(2))
    }

    /// The band that contains `hz`, if any.
    func band(containing hz: Int) -> Band? {
        bands.first { $0.contains(hz) }
    }
}
