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
    var frequencyHz: Int?
    var band: Band?                     // the band frequencyHz is in, if any
    var mode: OperatingMode?
    var filter: Int?
    var levels: [Level: Int] = [:]      // AF gain, RF gain, squelch, RF power: 0...255
    var sMeter: SMeter?
    var scope = ScopeSettings()
    var transmitting = false
    /// Where the radio takes transmit audio from in voice and data modes (nil until read).
    /// Audio from this app is only transmitted when the source is WLAN.
    var voiceModSource: ModSource?
    var dataModSource: ModSource?
    var transmitMeters = TransmitMeters()
    /// Why transmit last stopped on its own (time limit, lost connection, …), if it did.
    var transmitStopReason: String?

    var isConnected: Bool {
        if case .connected = connection { return true }
        return false
    }
}
