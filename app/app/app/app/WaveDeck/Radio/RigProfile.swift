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
    /// Main and sub bands (IC-9700): only the main band transmits, so it is selected at login.
    let hasSubBand: Bool
    /// A satellite mode in which the VFO commands are refused (IC-9700).
    let hasSatelliteMode: Bool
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
    let powerScale: MeterScale        // raw -> watts, or -> per cent of the band's maximum
    let powerIsPercentOfBand: Bool    // true: Po is a percentage of Band.maxPowerW (IC-9700)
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
    /// Bit of the 16 02 value that switches an external preamp (IC-9700: 02), kept as it is
    /// when the internal preamp is stepped; 0 if the radio has none.
    let externalPreampFlag: UInt8
    let attenuatorValue: UInt8        // CI-V 11 value when the attenuator is on (BCD dB)
    let ritStepHz: Int                // RIT − / + step
    let ritLimitHz: Int               // RIT offset range ±

    // Repeater
    // Transmit audio source (MOD Input menu items, read and set with CI-V 1A 05)
    let voiceModInputItem: MenuItem   // DATA OFF MOD: source in the voice modes
    let dataModInputItem: MenuItem    // DATA MOD: source in the data modes
    let modSourceNames: [UInt8: String]   // menu value -> the radio's name for the source
    let networkModSource: ModSource   // the value that takes audio from the network
    var networkAudioName: String { modSourceName(networkModSource) }

    let duplexOffsets: [Int]          // Hz, offered in the offset menu
    let ctcssTones: [Int]             // tone ×10, as the radio accepts them

    // Features that only some radios have, or that WaveDeck only knows the layout of for some
    // (defaults: none; the IC-705 sets them all)
    /// Supply voltage (Vd) and current (Id) meters, CI-V 15 15 / 15 16.
    var supplyVoltageScale: MeterScale? = nil
    var supplyCurrentScale: MeterScale? = nil
    /// A GPS receiver whose position can be read (CI-V 23 00).
    var hasGPS = false
    /// Band codes for the band stacking registers (CI-V 1A 01), by band name.
    var bandStackCodes: [String: UInt8] = [:]
    /// Memory channels a group (CI-V 08, 1A 00), and groups; 0: memories are not offered.
    var memoryChannelCount = 0
    var memoryGroupCount = 0

    static let ic705 = RigProfile(
        modelName: "IC-705",
        defaultCIVAddress: 0xA4,
        controllerAddress: 0xE0,
        modes: [.lsb, .usb, .am, .cw, .rtty, .fm, .wfm, .cwReverse, .rttyReverse, .dv],
        bands: Band.ic705,
        hasSubBand: false,
        hasSatelliteMode: false,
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
        powerIsPercentOfBand: false,
        swrScale: MeterScale(points: [(0, 1), (48, 1.5), (80, 2), (120, 3), (240, 6)]),
        alcScale: MeterScale(points: [(0, 0), (120, 1), (255, 2)]),
        maxTransmitSeconds: 180,
        pollInterval: 1.0,
        meterInterval: 0.25,
        commandTimeout: 0.5,
        preampLevels: [0, 1, 2],
        singlePreampFromHz: 100_000_000,
        externalPreampFlag: 0,
        attenuatorValue: 0x20,
        ritStepHz: 10,
        ritLimitHz: 9_999,
        // IC-705 CI-V Reference Guide: items 0118 (DATA OFF MOD) and 0119 (DATA MOD).
        voiceModInputItem: MenuItem(0x01, 0x18),
        dataModInputItem: MenuItem(0x01, 0x19),
        modSourceNames: [0: "MIC", 1: "USB", 2: "MIC,USB", 3: "WLAN"],
        networkModSource: ModSource(value: 3),
        duplexOffsets: [100_000, 500_000, 600_000, 1_000_000, 1_600_000, 5_000_000, 7_000_000, 7_600_000],
        // The IC-705's 48 CTCSS tones (from wfview rigs/IC-705.rig).
        ctcssTones: [670, 693, 719, 744, 770, 797, 825, 854, 885, 915, 948, 974, 1000, 1035, 1072,
                     1109, 1148, 1188, 1230, 1273, 1318, 1365, 1413, 1462, 1514, 1567, 1598, 1622,
                     1655, 1679, 1738, 1773, 1799, 1835, 1862, 1928, 1966, 1995, 2035, 2065, 2107,
                     2181, 2257, 2291, 2336, 2418, 2503, 2541],
        // IC-705 CI-V Reference Guide: Vd 0000 = 0 V, 0075 = 5 V, 0241 = 16 V;
        // Id 0000 = 0 A, 0121 = 2 A, 0241 = 4 A.
        supplyVoltageScale: MeterScale(points: [(0, 0), (75, 5), (241, 16)]),
        supplyCurrentScale: MeterScale(points: [(0, 0), (121, 2), (241, 4)]),
        hasGPS: true,
        // IC-705 CI-V Reference Guide, band stacking register: 01 = 1.9 MHz ... 14 = 430 MHz
        // (11 WFM, 12 Air band and 15 general coverage have no amateur band here).
        bandStackCodes: ["160m": 0x01, "80m": 0x02, "40m": 0x03, "30m": 0x04, "20m": 0x05, "17m": 0x06,
                         "15m": 0x07, "12m": 0x08, "10m": 0x09, "6m": 0x10, "2m": 0x13, "70cm": 0x14],
        memoryChannelCount: 100,
        memoryGroupCount: 100)

    /// The IC-9700: the same command set as the IC-705 for everything WaveDeck uses, on 2 m,
    /// 70 cm and 23 cm. Not yet tested with a radio. Values marked (guide) are from the IC-9700
    /// CI-V Reference Guide; the rest follow the IC-705, which shares the platform.
    static let ic9700 = RigProfile(
        modelName: "IC-9700",
        defaultCIVAddress: 0xA2,                                        // (guide)
        controllerAddress: 0xE0,
        modes: [.lsb, .usb, .am, .cw, .rtty, .fm, .cwReverse, .rttyReverse, .dv, .dd],
        bands: Band.ic9700,
        hasSubBand: true,                                               // (guide) 07 D0 / D1 / D2
        hasSatelliteMode: true,                                         // (guide) 16 5A
        filters: [1, 2, 3],
        filterWidthsHz: [.lsb: [3_000, 2_400, 1_800], .usb: [3_000, 2_400, 1_800],
                         .cw: [1_200, 500, 250], .cwReverse: [1_200, 500, 250],
                         .rtty: [2_400, 500, 250], .rttyReverse: [2_400, 500, 250],
                         .am: [9_000, 6_000, 3_000], .fm: [15_000, 10_000, 7_000],
                         .dv: [15_000, 10_000, 7_000]],
        dataFilterWidthsHz: [1_200, 500, 250],
        defaultTuningStep: 1_000,
        scopeMaxAmplitude: 160,                                         // (guide) 0...160, 475 points
        scopeHalfSpans: [2_500, 5_000, 10_000, 25_000, 50_000, 100_000, 250_000, 500_000],
        scopeRefRange: -20...20,                                        // (guide) 0.5 dB steps
        scopeRefStep: 0.5,
        sMeterScale: MeterScale(points: [(0, -54), (10, -48), (30, -36), (60, -24), (90, -12), (120, 0), (241, 64)]),
        // (guide) Po is 0...100 % of the band's maximum: 0143 = 50 %, 0213 = 100 %. It is turned
        // into watts with the band's maximum (100 W on 2 m, 75 W on 70 cm, 10 W on 23 cm).
        powerScale: MeterScale(points: [(0, 0), (143, 50), (213, 100), (255, 120)]),
        powerIsPercentOfBand: true,
        swrScale: MeterScale(points: [(0, 1), (48, 1.5), (80, 2), (120, 3), (240, 6)]),       // (guide)
        alcScale: MeterScale(points: [(0, 0), (120, 1), (255, 2)]),                           // (guide)
        maxTransmitSeconds: 180,
        pollInterval: 1.0,
        meterInterval: 0.25,
        commandTimeout: 0.5,
        // (guide) 16 02: 00 off, 01 internal preamp, 02 external, 03 both. WaveDeck steps the
        // internal one and leaves the external one as the radio has it.
        preampLevels: [0, 1],
        singlePreampFromHz: 0,
        externalPreampFlag: 0x02,
        attenuatorValue: 0x10,                                          // (guide) 10 dB
        ritStepHz: 10,
        ritLimitHz: 9_999,
        // (guide) items 0115 (DATA OFF MOD) and 0116 (DATA MOD); 05 is LAN.
        voiceModInputItem: MenuItem(0x01, 0x15),
        dataModInputItem: MenuItem(0x01, 0x16),
        modSourceNames: [0: "MIC", 1: "ACC", 2: "MIC,ACC", 3: "USB", 4: "MIC,USB", 5: "LAN"],
        networkModSource: ModSource(value: 5),
        duplexOffsets: [100_000, 500_000, 600_000, 1_000_000, 1_600_000, 5_000_000, 7_000_000, 7_600_000,
                        12_000_000, 20_000_000],
        ctcssTones: RigProfile.ic705.ctcssTones)

    /// Passband width of `filter` (1...3) in `mode`, in Hz, if known. SSB in DATA mode
    /// (USB-D, LSB-D) uses the narrower data widths.
    func filterWidthHz(_ filter: Int, mode: OperatingMode?, dataMode: Bool) -> Int? {
        guard let mode, let widths = (dataMode && (mode == .usb || mode == .lsb)) ? dataFilterWidthsHz
                                                                                  : filterWidthsHz[mode],
              widths.indices.contains(filter - 1) else { return nil }
        return widths[filter - 1]
    }

    /// Every radio WaveDeck has a profile for.
    static let all: [RigProfile] = [.ic705, .ic9700]

    /// The profile for the name the radio gives at login (e.g. "IC-705"), if there is one.
    static func matching(radioName: String) -> RigProfile? {
        let key = normalised(radioName)
        guard !key.isEmpty else { return nil }
        return all.first { key.contains(normalised($0.modelName)) }
    }

    /// "IC-705" and "ic705" compare equal.
    private static func normalised(_ text: String) -> String {
        String(text.uppercased().filter { $0.isLetter || $0.isNumber })
    }

    /// The radio's name for a MOD Input value, e.g. "WLAN".
    func modSourceName(_ source: ModSource) -> String {
        modSourceNames[source.value] ?? "input \(source.value)"
    }

    /// Transmit power in watts for a raw Po reading at `hz`.
    func powerWatts(raw: Int, atHz hz: Int?) -> Double {
        let value = powerScale.value(forRaw: raw)
        guard powerIsPercentOfBand else { return value }
        let maximum = hz.flatMap { band(containing: $0)?.maxPowerW }
            ?? bands.compactMap(\.maxPowerW).max() ?? 0
        return value / 100 * maximum
    }

    /// The attenuation in dB of `attenuatorValue` (BCD, 0x20 = 20 dB).
    var attenuatorDB: Int { Int(attenuatorValue >> 4) * 10 + Int(attenuatorValue & 0x0F) }

    /// The 16 02 value after `current`: the internal preamp steps on, and an external preamp
    /// stays as it is.
    func nextPreamp(after current: UInt8, atHz hz: Int?) -> UInt8? {
        let external = current & externalPreampFlag
        return preampLevels(atHz: hz).cycled(after: current & ~externalPreampFlag).map { $0 | external }
    }

    /// Name shown for a 16 02 value: P.AMP1 / P.AMP2 where there are two, P.AMP where there is
    /// one, with EXT for an external preamp.
    func preampTitle(_ value: UInt8, atHz hz: Int?) -> String {
        let internalLevel = value & ~externalPreampFlag
        let name = preampLevels(atHz: hz).count <= 2 || internalLevel == 0 ? "P.AMP" : "P.AMP\(internalLevel)"
        guard value & externalPreampFlag != 0 else { return name }
        return internalLevel == 0 ? "EXT" : name + "+EXT"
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
