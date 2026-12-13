// CI-V CODEC LAYER
// Everything the app understands from the radio. Add new messages here, then teach
// CIVCodec how to decode them.

import Foundation

enum RadioMessage: Sendable {
    case frequency(hz: Int)                       // read reply or change report
    case mode(OperatingMode, filter: Int)         // read reply or change report
    case level(Level, value: Int)                 // 0...255
    case sMeter(raw: Int)                         // 0...255 (0 = S0, 120 = S9 on the IC-705)
    case scopeWave(ScopeWavePart)
    case ok
    case notGood
    /// A frame the codec does not decode yet. Handy while adding commands.
    case other(CIVFrame)
}
