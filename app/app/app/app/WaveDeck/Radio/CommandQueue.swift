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
    /// Called when a command that expects a reply is finished: with the reply frame,
    /// or nil if it timed out. Lets the owner react to a refusal (FA, "not good").
    var onFinished: (RadioCommand, CIVFrame?) -> Void = { _, _ in }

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

    /// Like enqueue, but goes ahead of everything waiting (for urgent commands such as PTT).
    func enqueueFirst(_ command: RadioCommand) {
        waiting.removeAll { $0.isSameKind(as: command) }
        waiting.insert(command, at: 0)
        sendNextIfIdle()
    }

    /// Drops waiting commands of the same kind as `command` (one already sent is unaffected).
    func cancelWaiting(like command: RadioCommand) {
        waiting.removeAll { $0.isSameKind(as: command) }
    }

    /// Drops waiting commands that `matches` picks out (one already sent is unaffected).
    func cancelWaiting(where matches: (RadioCommand) -> Bool) {
        waiting.removeAll(where: matches)
    }

    /// Offer every frame from the radio; the queue moves on when it sees the reply it is waiting for.
    func handle(_ frame: CIVFrame) {
        guard let current = inFlight, CIVCodec.isReply(frame, to: current) else { return }
        finishCurrent(reply: frame)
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
                self?.finishCurrent(reply: nil)               // no reply: give up and move on
            }
        }
    }

    private func finishCurrent(reply: CIVFrame?) {
        timeoutTask?.cancel()
        timeoutTask = nil
        let finished = inFlight
        inFlight = nil
        if let finished { onFinished(finished, reply) }
        sendNextIfIdle()
    }
}
