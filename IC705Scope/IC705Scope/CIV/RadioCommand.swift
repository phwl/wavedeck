// CI-V CODEC LAYER
// Everything the app can ask the radio to do. Add new commands here, then teach
// CIVCodec how to encode them.

import Foundation

enum RadioCommand: Equatable, Sendable {
    case readFrequency
    case readMode
    case setFrequency(hz: Int)
    case setMode(OperatingMode, filter: Int)
    case scope(on: Bool)
    case scopeDataOutput(on: Bool)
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
        case .setFrequency, .setMode, .scope, .scopeDataOutput: return .acknowledgement
        case .raw: return .noReply
        }
    }

    var isRead: Bool {
        if case .data = reply { return true }
        return false
    }

    /// True if `other` is the same kind of command, so a newer one can replace it in the queue.
    func isSameKind(as other: RadioCommand) -> Bool {
        switch (self, other) {
        case (.setFrequency, .setFrequency), (.setMode, .setMode),
             (.scope, .scope), (.scopeDataOutput, .scopeDataOutput):
            return true
        default:
            return self == other
        }
    }
}
