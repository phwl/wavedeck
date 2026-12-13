// RADIO CONTROL LAYER
//
// CI-V is request-and-reply, and the radio copes badly with a flood of commands.
// The queue sends one command at a time and waits for its reply (or a timeout)
// before sending the next.
//
//   - A read that is already queued is not queued twice.
//   - A newer set replaces an older queued set of the same kind, so dragging a
//     tuning control sends only the latest frequency.
//
// Main thread only.

import Foundation

@MainActor
final class CommandQueue {

    /// Called to actually transmit a command. Set by the owner.
    var transmit: (RadioCommand) -> Void = { _ in }

    private let timeout: Double
    private var waiting: [RadioCommand] = []
    private var inFlight: RadioCommand?
    private var timeoutTask: Task<Void, Never>?

    init(timeout: Double) {
        self.timeout = timeout
    }

    func enqueue(_ command: RadioCommand) {
        if command.isRead {
            if inFlight == command || waiting.contains(command) { return }
        } else {
            waiting.removeAll { $0.isSameKind(as: command) }
        }
        waiting.append(command)
        sendNextIfIdle()
    }

    /// Offer every frame from the radio; the queue moves on when it sees the reply it is waiting for.
    func handle(_ frame: CIVFrame) {
        guard let current = inFlight, CIVCodec.isReply(frame, to: current) else { return }
        finishCurrent()
    }

    /// Drops everything, e.g. after a disconnect.
    func reset() {
        timeoutTask?.cancel()
        timeoutTask = nil
        inFlight = nil
        waiting.removeAll()
    }

    private func sendNextIfIdle() {
        while inFlight == nil, !waiting.isEmpty {
            let command = waiting.removeFirst()
            transmit(command)
            guard command.reply != .noReply else { continue }   // nothing to wait for

            inFlight = command
            let nanoseconds = UInt64(timeout * 1_000_000_000)
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: nanoseconds)
                guard !Task.isCancelled else { return }
                self?.finishCurrent()                         // no reply: give up and move on
            }
        }
    }

    private func finishCurrent() {
        timeoutTask?.cancel()
        timeoutTask = nil
        inFlight = nil
        sendNextIfIdle()
    }
}
