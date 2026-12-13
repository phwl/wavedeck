// CI-V CODEC LAYER
// Everything the app can ask the radio to do. Add new commands here, then teach
// CIVCodec how to encode them.

import Foundation

enum RadioCommand: Equatable, Sendable {
    // Frequency and mode
    case readFrequency
    case readMode
    case setFrequency(hz: Int)
    case setMode(OperatingMode, filter: Int)

    // Levels and meters
    case readLevel(Level)
    case setLevel(Level, value: Int)         // 0...255
    case readMeter(Meter)

    // Receiver functions: preamp, attenuator, AGC, NB, NR, RIT on/off (value as sent, e.g. 0x20 = 20 dB)
    case readFunction(RadioFunction)
    case setFunction(RadioFunction, value: UInt8)
    case readRITOffset
    case setRITOffset(hz: Int)               // -9999...+9999
    case readDataMode
    case setDataMode(on: Bool, filter: Int)  // DATA (USB-D etc.) with its filter 1...3

    // Repeater (FM / DV)
    case readDuplex
    case setDuplex(Duplex)
    case readDuplexOffset
    case setDuplexOffset(hz: Int)            // 0 ... 99.9999 MHz in 100 Hz steps
    case readToneFrequency
    case setToneFrequency(tenths: Int)       // CTCSS tone ×10, e.g. 885 = 88.5 Hz

    // Transmit
    case readTransmit
    case setTransmit(Bool)
    case readModInput(dataMode: Bool)        // false: voice modes, true: data modes
    case setModInput(dataMode: Bool, ModSource)

    // Band scope
    case scope(on: Bool)
    case scopeDataOutput(on: Bool)
    case readScopeMode
    case setScopeMode(ScopeMode)
    case readScopeSpan
    case setScopeSpan(halfSpanHz: Int)
    case readScopeRef
    case setScopeRef(dB: Double)             // -20...+20 in 0.5 dB steps
    case readScopeSpeed
    case setScopeSpeed(ScopeSpeed)

    /// Any other command: CI-V code plus data. The queue does not wait for a reply.
    case raw([UInt8])

    /// How the radio answers this command.
    enum Reply: Equatable {
        case data(code: [UInt8])     // a frame with the same code (read commands)
        case acknowledgement         // FB (OK) or FA (not good) (set commands)
        case noReply
    }

    var reply: Reply {
        switch self {
        case .readFrequency: return .data(code: CIVCode.readFrequency)
        case .readMode: return .data(code: CIVCode.readMode)
        case .readLevel(let level): return .data(code: level.code)
        case .readMeter(let meter): return .data(code: meter.code)
        case .readTransmit: return .data(code: CIVCode.transmit)
        case .readFunction(let function): return .data(code: function.code)
        case .readRITOffset: return .data(code: CIVCode.ritOffset)
        case .readDataMode: return .data(code: CIVCode.dataMode)
        case .readDuplex: return .data(code: CIVCode.duplex)
        case .readDuplexOffset: return .data(code: CIVCode.readDuplexOffset)
        case .readToneFrequency: return .data(code: CIVCode.toneFrequency)
        case .readModInput(let dataMode):
            return .data(code: dataMode ? CIVCode.dataModInput : CIVCode.dataOffModInput)
        case .readScopeMode: return .data(code: CIVCode.scopeMode)
        case .readScopeSpan: return .data(code: CIVCode.scopeSpan)
        case .readScopeRef: return .data(code: CIVCode.scopeRef)
        case .readScopeSpeed: return .data(code: CIVCode.scopeSpeed)
        case .setFrequency, .setMode, .setLevel, .setTransmit, .setModInput,
             .setFunction, .setRITOffset, .setDataMode, .setDuplex, .setDuplexOffset, .setToneFrequency,
             .scope, .scopeDataOutput, .setScopeMode, .setScopeSpan, .setScopeRef, .setScopeSpeed:
            return .acknowledgement
        case .raw:
            return .noReply
        }
    }

    var isRead: Bool {
        if case .data = reply { return true }
        return false
    }

    /// True if `other` is the same kind of command, so a newer one can replace it in the queue.
    func isSameKind(as other: RadioCommand) -> Bool {
        switch (self, other) {
        case (.setFrequency, .setFrequency), (.setMode, .setMode), (.setTransmit, .setTransmit),
             (.scope, .scope), (.scopeDataOutput, .scopeDataOutput),
             (.setScopeMode, .setScopeMode), (.setScopeSpan, .setScopeSpan),
             (.setScopeRef, .setScopeRef), (.setScopeSpeed, .setScopeSpeed):
            return true
        case (.setModInput(let a, _), .setModInput(let b, _)):
            return a == b
        case (.setFunction(let a, _), .setFunction(let b, _)):
            return a == b
        case (.setRITOffset, .setRITOffset), (.setDataMode, .setDataMode),
             (.setDuplex, .setDuplex), (.setDuplexOffset, .setDuplexOffset),
             (.setToneFrequency, .setToneFrequency):
            return true
        case (.setLevel(let a, _), .setLevel(let b, _)):
            return a == b                    // a newer AF gain replaces an older one, etc.
        default:
            return self == other
        }
    }
}
