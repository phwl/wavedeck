// RADIO CONTROL LAYER
// Snapshot of what we know about the radio. The GUI watches this; add fields here
// as the app learns to read more (S-meter, power, VFO, …).

import Foundation

struct RigState: Equatable, Sendable {

    enum Connection: Equatable, Sendable {
        case disconnected(error: String?)
        case connecting(step: String)
        case connected
    }

    var connection: Connection = .disconnected(error: nil)
    var radioName = ""
    var frequencyHz: Int?
    var band: Band?                     // the band frequencyHz is in, if any
    var mode: OperatingMode?
    var filter: Int?
    var levels: [Level: Int] = [:]      // AF gain, RF gain, squelch: 0...255
    var sMeter: SMeter?

    var isConnected: Bool {
        if case .connected = connection { return true }
        return false
    }
}
