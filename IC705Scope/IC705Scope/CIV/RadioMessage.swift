// CI-V CODEC LAYER
// Everything the app understands from the radio. Add new messages here, then teach
// CIVCodec how to decode them.

import Foundation

enum RadioMessage: Sendable {
    case frequency(hz: Int)                       // read reply or change report
    case mode(OperatingMode, filter: Int)         // read reply or change report
    case scopeWave(ScopeWavePart)
    case ok
    case notGood
    /// A frame the codec does not decode yet. Handy while adding commands.
    case other(CIVFrame)
}
