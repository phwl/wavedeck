// RADIO CONTROL LAYER
// Snapshot of what we know about the radio. The GUI watches this; add fields here
// as the app learns to read more.

import Foundation

struct RigState: Equatable, Sendable {

    enum Connection: Equatable, Sendable {
        case disconnected(error: String?)
        case connecting(step: String)
        case connected
    }

    struct ScopeSettings: Equatable, Sendable {
        var mode: ScopeMode?
        var halfSpanHz: Int?
        var refDB: Double?
        var speed: ScopeSpeed?
    }

    struct TransmitMeters: Equatable, Sendable {
        var powerWatts: Double?
        var swr: Double?
        var alc: Double?            // 0...2, above 1 is too much drive
    }

    var connection: Connection = .disconnected(error: nil)
    var radioName = ""
    var profileName = ""               // model of the profile in use, set at login
    var profileMatched = true           // false: the radio is a model with no profile
    var detectedModel = ""             // model identified at login ("IC-705"), or "ID xx" if unknown
    var subBandSelected = false         // IC-9700: the sub band is selected, so what is shown is not
                                        // the band that transmits
    var satelliteMode = false           // IC-9700: satellite mode, in which WaveDeck cannot work
    var frequencyHz: Int?
    var band: Band?                     // the band frequencyHz is in, if any
    var mode: OperatingMode?
    var filter: Int?
    var levels: [Level: Int] = [:]      // AF gain, RF gain, squelch, RF power: 0...255
    var sMeter: SMeter?
    var scope = ScopeSettings()
    /// Preamp, attenuator, AGC, NB, NR and RIT on/off, as the radio reports them (raw byte).
    var functions: [RadioFunction: UInt8] = [:]
    var ritOffsetHz: Int?
    var dataMode: Bool?                 // DATA on (USB-D, LSB-D, ...)
    /// Repeater settings (FM / DV): shift, offset and CTCSS tone ×10. TONE / TSQL are in functions.
    var duplex: Duplex?
    var duplexOffsetHz: Int?
    var toneTenths: Int?
    var transmitting = false
    /// Where the radio takes transmit audio from in voice and data modes (nil until read).
    /// Audio from this app is only transmitted when the source is WLAN.
    var voiceModSource: ModSource?
    var dataModSource: ModSource?
    var transmitMeters = TransmitMeters()
    /// Supply voltage (Vd) and current (Id), on radios that report them.
    var supplyVolts: Double?
    var supplyAmps: Double?

    // VFOs. The radio cannot be asked which VFO is selected, so `vfo` is the one this app
    // last selected (nil until then). Split on/off is reported with the duplex setting (0F).
    var vfo: VFO?
    var otherVFOHz: Int?               // the unselected VFO: the transmit frequency in split

    // Memories, as read from the radio, and whether this app put the radio in memory mode.
    var memoryGroup = 0
    var memories: [Int: MemoryChannel] = [:]        // by channel, in memoryGroup
    var memoryMode = false
    var memoryChannel: Int?

    /// The band stacking registers (1...3) of the band last asked about.
    var bandStack: [Int: BandStackEntry] = [:]
    var bandStackCode: UInt8?

    /// The radio's GPS position and when it was read (nil: no fix, or no GPS).
    var radioPosition: RadioPosition?
    var radioPositionRead: Date?
    /// Why transmit last stopped on its own (time limit, lost connection, …), if it did.
    var transmitStopReason: String?

    /// True if a two-state function (NB, NR, RIT, attenuator) is on.
    func isOn(_ function: RadioFunction) -> Bool { (functions[function] ?? 0) != 0 }

    /// Modes in which the repeater controls apply.
    var usesRepeater: Bool { mode == .fm || mode == .dv }

    var split: Bool { duplex == .splitOn }
    var notchWidth: NotchWidth? { functions[.notchWidth].flatMap { NotchWidth(rawValue: $0) } }
    var breakIn: BreakIn? { functions[.breakIn].flatMap { BreakIn(rawValue: $0) } }
    var isCW: Bool { mode == .cw || mode == .cwReverse }

    var agc: AGCSpeed? { functions[.agc].flatMap { AGCSpeed(rawValue: $0) } }

    var isConnected: Bool {
        if case .connected = connection { return true }
        return false
    }
}
