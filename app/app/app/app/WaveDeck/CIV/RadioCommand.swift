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
    case readTransceiverID                   // 19 00: which model the radio is
    case selectMainBand                      // 07 D0 (IC-9700: the band that transmits)
    case readBandSelection                   // 07 D2: main or sub selected
    case readSatelliteMode                   // 16 5A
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
    case readMenu(MenuItem)                  // 1A 05: a menu setting, e.g. MOD Input
    case setMenu(MenuItem, value: UInt8)

    // CW
    case sendCW(String)                      // 17: at most 30 characters (CWText.chunks)
    case stopCW                              // 17 FF

    // VFOs and split (split on/off is setDuplex(.splitOn / .splitOff))
    case selectVFO(VFO)
    case equalizeVFOs                        // A = B
    case exchangeVFOs                        // A <-> B
    case readUnselectedVFOFrequency          // 25 01: the other VFO (the transmit frequency in split)
    case setUnselectedVFOFrequency(hz: Int)

    // Memories and band stacking registers
    case vfoMode                             // 07: leave memory mode
    case selectMemoryGroup(Int)              // 08 A0: 0...99
    case selectMemoryChannel(Int)            // 08: 0...99, switches the radio to memory mode
    case writeMemory                         // 09: the VFO's contents to the selected channel
    case readMemory(group: Int, channel: Int)   // 1A 00
    case readBandStack(bandCode: UInt8, register: Int)   // 1A 01, register 1...3

    // GPS
    case readPosition                        // 23 00

    // Band scope
    case scope(on: Bool)
    case scopeDataOutput(on: Bool)
    case selectMainScope                     // 27 12 00 (IC-9700: main or sub scope)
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
        case .readTransceiverID: return .data(code: CIVCode.transceiverID)
        case .readBandSelection: return .data(code: CIVCode.bandSelection)
        case .readSatelliteMode: return .data(code: CIVCode.satelliteMode)
        case .readDuplex: return .data(code: CIVCode.duplex)
        case .readDuplexOffset: return .data(code: CIVCode.readDuplexOffset)
        case .readToneFrequency: return .data(code: CIVCode.toneFrequency)
        case .readMenu(let item):
            return .data(code: CIVCode.menuSetting + item.bytes)
        case .readScopeMode: return .data(code: CIVCode.scopeMode)
        case .readScopeSpan: return .data(code: CIVCode.scopeSpan)
        case .readScopeRef: return .data(code: CIVCode.scopeRef)
        case .readScopeSpeed: return .data(code: CIVCode.scopeSpeed)
        case .readUnselectedVFOFrequency: return .data(code: CIVCode.unselectedVFOFrequency)
        case .readMemory(let group, let channel):
            return .data(code: CIVCode.memoryContents + BCD.levelBytes(group, max: 99) + BCD.levelBytes(channel, max: 99))
        case .readBandStack(let band, let register):
            return .data(code: CIVCode.bandStack + [band, BCD.intToByte(register)])
        case .readPosition: return .data(code: CIVCode.position)
        case .setFrequency, .setMode, .setLevel, .setTransmit, .setMenu,
             .setFunction, .setRITOffset, .setDataMode, .setDuplex, .setDuplexOffset, .setToneFrequency,
             .selectMainBand, .selectMainScope,
             .scope, .scopeDataOutput, .setScopeMode, .setScopeSpan, .setScopeRef, .setScopeSpeed,
             .sendCW, .stopCW, .selectVFO, .equalizeVFOs, .exchangeVFOs, .setUnselectedVFOFrequency,
             .vfoMode, .selectMemoryGroup, .selectMemoryChannel, .writeMemory:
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
        case (.setMenu(let a, _), .setMenu(let b, _)):
            return a == b
        case (.setFunction(let a, _), .setFunction(let b, _)):
            return a == b
        case (.setRITOffset, .setRITOffset), (.setDataMode, .setDataMode),
             (.setDuplex, .setDuplex), (.setDuplexOffset, .setDuplexOffset),
             (.setToneFrequency, .setToneFrequency), (.setUnselectedVFOFrequency, .setUnselectedVFOFrequency):
            return true
        case (.setLevel(let a, _), .setLevel(let b, _)):
            return a == b                    // a newer AF gain replaces an older one, etc.
        case (.sendCW, _), (.writeMemory, _), (.selectMemoryChannel, _), (.selectMemoryGroup, _), (.vfoMode, _):
            return false                     // each one counts: never dropped for a later one
        default:
            return self == other
        }
    }
}
