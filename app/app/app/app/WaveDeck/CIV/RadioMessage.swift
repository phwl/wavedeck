// CI-V CODEC LAYER
// Everything the app understands from the radio. Add new messages here, then teach
// CIVCodec how to decode them.

import Foundation

enum RadioMessage: Sendable {
    case frequency(hz: Int)                       // read reply or change report
    case mode(OperatingMode, filter: Int)         // read reply or change report
    case level(Level, value: Int)                 // 0...255
    case meter(Meter, raw: Int)                   // 0...255 (S-meter: 0 = S0, 120 = S9 on the IC-705)
    case transmitting(Bool)
    case function(RadioFunction, value: UInt8)
    case ritOffset(hz: Int)
    case dataMode(on: Bool, filter: Int)
    case transceiverID(UInt8)                     // 19 00: the model's ID, its default CI-V address
    case bandSelection(sub: Bool)                 // 07 D2: the sub band is selected (IC-9700)
    case satelliteMode(Bool)                      // 16 5A (IC-9700)
    case duplex(Duplex)
    case duplexOffset(hz: Int)
    case toneFrequency(tenths: Int)
    case menuSetting(MenuItem, value: UInt8)       // 1A 05 item, one-byte value
    case scopeMode(ScopeMode)
    case scopeSpan(halfSpanHz: Int)
    case scopeRef(dB: Double)
    case scopeSpeed(ScopeSpeed)
    case scopeWave(ScopeWavePart)
    case unselectedVFOFrequency(hz: Int)          // 25 01
    case memory(MemoryChannel)                    // 1A 00
    case bandStack(BandStackEntry)                // 1A 01
    case position(RadioPosition?)                 // 23 00 (nil: no usable fix)
    case ok
    case notGood
    /// A frame the codec does not decode yet. Handy while adding commands.
    case other(CIVFrame)
}
