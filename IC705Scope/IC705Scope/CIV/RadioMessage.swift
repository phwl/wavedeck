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
    case duplex(Duplex)
    case duplexOffset(hz: Int)
    case toneFrequency(tenths: Int)
    case modInput(dataMode: Bool, ModSource)
    case scopeMode(ScopeMode)
    case scopeSpan(halfSpanHz: Int)
    case scopeRef(dB: Double)
    case scopeSpeed(ScopeSpeed)
    case scopeWave(ScopeWavePart)
    case ok
    case notGood
    /// A frame the codec does not decode yet. Handy while adding commands.
    case other(CIVFrame)
}
