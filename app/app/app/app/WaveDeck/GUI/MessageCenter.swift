// GUI LAYER
//
// APRS messaging (APRS Protocol Reference 1.0.1, chapter 14).
//   Incoming: messages addressed to this station's call sign (Beacon tab) are kept by
//             conversation. A numbered message is acknowledged at once, and again each
//             time it is repeated (the sender repeats it until an acknowledgement arrives),
//             but a repeat is not shown twice.
//   Outgoing: each message gets a number and is sent through the packet send queue
//             (CSMA), then sent again after 30, 60, 120 and 240 s until it is acknowledged
//             or rejected. After five attempts it is marked as not acknowledged.
// Messages are kept between launches (the last 300).

import Foundation

@MainActor
final class MessageCenter: ObservableObject {

    struct Message: Identifiable, Codable, Equatable, Sendable {
        enum Status: String, Codable, Sendable {
            case received, sending, acknowledged, rejected, failed
        }
        let id: UUID
        let station: String                     // the other station
        let incoming: Bool
        let text: String
        let number: String?
        let time: Date
        var status: Status
        var attempts = 0
    }

    struct Conversation: Identifiable {
        let id: String                          // the other station
        let last: Message
        let unread: Int
    }

    @Published private(set) var messages: [Message] = []
    @Published private(set) var unread: [String: Int] = [:]

    /// Set by PacketModel.
    var sendFrame: ((AX25Frame) -> Void)?
    var ownCall: (() -> AX25Address?)?
    var path: (() -> [AX25Address])?

    let maximumAttempts = 5
    private let retryDelays: [Double] = [30, 60, 120, 240, 240]     // after attempts 1...5
    private let duplicateWindow = 1800.0        // a repeat within 30 min is the same message
    private let keep = 300
    private var retryTasks: [UUID: Task<Void, Never>] = [:]
    private var heard: [String: Date] = [:]     // "SOURCE#number" -> first heard
    private var nextNumber: Int
    private let storageKey: String

    /// `storageKey` names the saved messages; tests use their own so as not to touch the app's.
    init(storageKey: String = "aprsMessages") {
        self.storageKey = storageKey
        let defaults = UserDefaults.standard
        nextNumber = max(1, defaults.integer(forKey: storageKey + ".nextNumber"))
        if let data = defaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([Message].self, from: data) {
            // Retries do not survive a restart.
            messages = saved.map { m in
                var m = m
                if m.status == .sending { m.status = .failed }
                return m
            }
        }
    }

    var unreadTotal: Int { unread.values.reduce(0, +) }

    /// Conversations, most recent first.
    var conversations: [Conversation] {
        var last: [String: Message] = [:]
        for m in messages where last[m.station].map({ $0.time < m.time }) ?? true {
            last[m.station] = m
        }
        return last.values.sorted { $0.time > $1.time }
            .map { Conversation(id: $0.station, last: $0, unread: unread[$0.station] ?? 0) }
    }

    func thread(with station: String) -> [Message] {
        messages.filter { $0.station == station }
    }

    func markRead(_ station: String) {
        if unread[station] != nil { unread[station] = nil }
    }

    func deleteConversation(_ station: String) {
        for m in messages where m.station == station { retryTasks.removeValue(forKey: m.id)?.cancel() }
        messages.removeAll { $0.station == station }
        unread[station] = nil
        save()
    }

    // MARK: Incoming

    /// An APRS message heard on the radio. Only those addressed to this station are kept.
    func received(from source: String, addressee: String, text: String, number: String?) {
        guard let me = ownCall?(), addressee.uppercased() == me.text else { return }
        let station = source.uppercased()
        switch APRSParser.messageKind(text: text, number: number) {
        case .ack(let n):
            settle(station: station, number: n, as: .acknowledged)
        case .reject(let n):
            settle(station: station, number: n, as: .rejected)
        case .text(let body, let n):
            if let n {
                acknowledge(station, number: n, from: me)       // every time: our last ack may have been lost
                let key = station + "#" + n
                if let first = heard[key], Date().timeIntervalSince(first) < duplicateWindow { return }
                heard[key] = Date()
            } else if let last = messages.last(where: { $0.station == station && $0.incoming }),
                      last.text == body, Date().timeIntervalSince(last.time) < 30 {
                return                                           // unnumbered repeat
            }
            append(Message(id: UUID(), station: station, incoming: true, text: body, number: n,
                           time: Date(), status: .received))
            unread[station, default: 0] += 1
        }
    }

    private func acknowledge(_ station: String, number: String, from me: AX25Address) {
        let info = APRSEncoder.ack(to: station, number: number)
        sendFrame?(AX25Frame(destination: BeaconSettings.destination, source: me, path: path?() ?? [],
                             info: Array(info.utf8)))
    }

    private func settle(station: String, number: String, as status: Message.Status) {
        guard let i = messages.lastIndex(where: {
            !$0.incoming && $0.station == station && $0.number == number && $0.status == .sending
        }) else { return }
        messages[i].status = status
        retryTasks.removeValue(forKey: messages[i].id)?.cancel()
        save()
    }

    // MARK: Outgoing

    /// Sends a message. Returns a reason if it cannot be sent, otherwise nil.
    @discardableResult
    func send(_ text: String, to station: String) -> String? {
        guard ownCall?() != nil else { return "Enter your call sign on the Beacon tab first." }
        let to = station.trimmingCharacters(in: .whitespaces).uppercased()
        guard let address = AX25Address(to) else { return "\(station) is not a call sign." }
        let body = text.trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty else { return nil }
        let number = String(nextNumber)
        nextNumber = nextNumber % 99_999 + 1
        UserDefaults.standard.set(nextNumber, forKey: storageKey + ".nextNumber")
        let message = Message(id: UUID(), station: address.text, incoming: false,
                              text: String(body.prefix(APRSEncoder.maximumMessageLength)),
                              number: number, time: Date(), status: .sending)
        append(message)
        transmit(message.id)
        return nil
    }

    /// Sends the message again now (after it failed, say).
    func retry(_ id: UUID) {
        guard let i = messages.firstIndex(where: { $0.id == id }), !messages[i].incoming else { return }
        messages[i].status = .sending
        messages[i].attempts = 0
        transmit(id)
    }

    private func transmit(_ id: UUID) {
        guard let i = messages.firstIndex(where: { $0.id == id }), messages[i].status == .sending,
              let me = ownCall?() else { return }
        messages[i].attempts += 1
        let m = messages[i]
        let info = APRSEncoder.message(to: m.station, text: m.text, number: m.number)
        sendFrame?(AX25Frame(destination: BeaconSettings.destination, source: me, path: path?() ?? [],
                             info: Array(info.utf8)))
        save()
        let delay = retryDelays[min(m.attempts, retryDelays.count) - 1]
        retryTasks[id]?.cancel()
        retryTasks[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.retryTasks[id] = nil
            guard let j = self.messages.firstIndex(where: { $0.id == id }),
                  self.messages[j].status == .sending else { return }
            if self.messages[j].attempts < self.maximumAttempts {
                self.transmit(id)
            } else {
                self.messages[j].status = .failed
                self.save()
            }
        }
    }

    // MARK: Storage

    private func append(_ message: Message) {
        messages.append(message)
        if messages.count > keep { messages.removeFirst(messages.count - keep) }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(messages) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
