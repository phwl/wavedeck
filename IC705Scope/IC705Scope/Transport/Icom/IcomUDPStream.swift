// TRANSPORT LAYER
//
// One UDP stream of Icom's network protocol (control, CI-V or audio).
// Handles what every stream has in common, so IcomNetworkLink never has to:
//
//   client -> "are you there"   radio -> "I am here"   (gives the radio's stream id)
//   client -> "are you ready"   radio -> "I am ready"  -> onReady
//   then: pings every 0.5 s, idle packets every 0.1 s, re-sending lost packets on request.
//
// Anything else the radio sends is passed to onPacket.
// All work happens on the queue given to init; callbacks fire on that queue.

import Foundation
import Network

final class IcomUDPStream: @unchecked Sendable {

    let label: String
    private(set) var ids: IcomPacket.StreamIDs
    private(set) var isReady = false

    var onReady: (() -> Void)?
    var onPacket: (([UInt8]) -> Void)?
    var onNotice: ((String) -> Void)?
    var onFailure: ((String) -> Void)?

    // Timing (seconds)
    private let helloInterval = 0.5
    private let maxHelloAttempts = 20
    private let pingInterval = 0.5
    private let idleInterval = 0.1
    private let silenceTimeout = 10.0

    private let queue: DispatchQueue
    private let connection: NWConnection

    private var trackedSeq: UInt16 = 1
    private var pingSeq: UInt16 = 0
    private var sentHistory: [UInt16: [UInt8]] = [:]
    private var sentOrder: [UInt16] = []
    private let historyLimit = 500

    private var gotHere = false
    private var isClosed = false
    private var helloAttempts = 0
    private var lastReceived = Date()

    private var helloTimer: DispatchSourceTimer?
    private var pingTimer: DispatchSourceTimer?
    private var idleTimer: DispatchSourceTimer?

    init(label: String, host: String, port: UInt16, localPort: UInt16? = nil, queue: DispatchQueue) {
        self.label = label
        self.queue = queue
        self.ids = .init(mine: UInt32.random(in: 0x0100_0000...0xFFFF_FF00), remote: 0)

        let params = NWParameters.udp
        if let localPort, let lp = NWEndpoint.Port(rawValue: localPort) {
            params.requiredLocalEndpoint = .hostPort(host: .ipv4(.any), port: lp)
            params.allowLocalEndpointReuse = true
        }
        connection = NWConnection(host: NWEndpoint.Host(host),
                                  port: NWEndpoint.Port(rawValue: port) ?? 50001,
                                  using: params)
    }

    // MARK: Lifecycle

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self, !self.isClosed else { return }
            switch state {
            case .ready:
                self.startHello()
            case .waiting(let error):
                // Usually "no route" or Local Network permission not granted yet.
                self.onNotice?("\(self.label): waiting (\(error.localizedDescription))")
            case .failed(let error):
                self.onFailure?("\(self.label): \(error.localizedDescription)")
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive()
    }

    /// Sends "disconnect" and closes the socket. Send any goodbye packets first.
    func close() {
        guard !isClosed else { return }
        stopTimers()
        if isReady { send(control(IcomPacket.Kind.disconnect)) }
        isClosed = true
        let conn = connection
        queue.asyncAfter(deadline: .now() + 0.3) { conn.cancel() }
    }

    // MARK: Sending

    /// Sends with the next sequence number and keeps a copy in case the radio asks for it again.
    func sendTracked(_ packet: [UInt8]) {
        var b = packet
        let seq = trackedSeq
        b.putLE16(seq, at: IcomPacket.Header.seq)
        trackedSeq &+= 1

        sentHistory[seq] = b
        sentOrder.append(seq)
        if sentOrder.count > historyLimit {
            sentHistory[sentOrder.removeFirst()] = nil
        }
        send(b)
    }

    func send(_ b: [UInt8]) {
        connection.send(content: Data(b), completion: .idempotent)
    }

    func control(_ type: UInt16, seq: UInt16 = 0) -> [UInt8] {
        IcomPacket.control(type: type, seq: seq, ids: ids)
    }

    // MARK: Receiving

    private func receive() {
        connection.receiveMessage { [weak self] data, _, _, error in
            guard let self, !self.isClosed else { return }
            if let data, !data.isEmpty {
                self.handle([UInt8](data))
            }
            if error == nil {
                self.receive()
            } else {
                // e.g. ICMP "port unreachable" while the radio starts up: keep listening.
                self.queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.receive() }
            }
        }
    }

    private func handle(_ b: [UInt8]) {
        guard b.count >= IcomPacket.Size.control else { return }
        lastReceived = Date()
        let type = b.le16(IcomPacket.Header.type)
        let seq = b.le16(IcomPacket.Header.seq)

        if b.count == IcomPacket.Size.control {
            handleControl(type: type, seq: seq, packet: b)
        } else if type == IcomPacket.Kind.retransmit {
            // List of sequence numbers to re-send.
            var i = IcomPacket.Size.control
            while i + 1 < b.count {
                retransmit(b.le16(i))
                i += 2
            }
        } else if b.count == IcomPacket.Size.ping && type == IcomPacket.Kind.ping {
            handlePing(b)
        } else {
            onPacket?(b)
        }
    }

    private func handleControl(type: UInt16, seq: UInt16, packet b: [UInt8]) {
        switch type {
        case IcomPacket.Kind.iAmHere:
            guard !gotHere else { return }
            gotHere = true
            ids.remote = b.le32(IcomPacket.Header.sentId)
            helloTimer?.cancel()
            helloTimer = nil
            startKeepalive()
            send(control(IcomPacket.Kind.ready, seq: 1))     // are you ready?
        case IcomPacket.Kind.ready:
            guard !isReady else { return }
            isReady = true
            onReady?()
        case IcomPacket.Kind.retransmit:
            retransmit(seq)
        case IcomPacket.Kind.disconnect:
            onFailure?("\(label): radio closed the stream")
        default:
            break                                            // idle
        }
    }

    private func retransmit(_ seq: UInt16) {
        if let p = sentHistory[seq] {
            send(p)
        } else {
            send(control(IcomPacket.Kind.data, seq: seq))    // fill the gap with an idle
        }
    }

    // MARK: Handshake and keepalive

    private func startHello() {
        guard helloTimer == nil, !gotHere else { return }
        helloTimer = makeRepeatingTimer(queue: queue, every: helloInterval) { [weak self] in
            guard let self else { return }
            self.helloAttempts += 1
            if self.helloAttempts > self.maxHelloAttempts {
                self.helloTimer?.cancel()
                self.helloTimer = nil
                self.onFailure?("\(self.label): no reply from the radio. Check the IP address and that Network Control is on.")
                return
            }
            self.send(self.control(IcomPacket.Kind.areYouThere))
        }
    }

    private func startKeepalive() {
        lastReceived = Date()
        pingTimer = makeRepeatingTimer(queue: queue, every: pingInterval) { [weak self] in
            guard let self else { return }
            if Date().timeIntervalSince(self.lastReceived) > self.silenceTimeout {
                self.onFailure?("\(self.label): connection lost")
                return
            }
            self.send(IcomPacket.ping(seq: self.pingSeq, time: Self.millisecondsToday(), ids: self.ids))
        }
        idleTimer = makeRepeatingTimer(queue: queue, every: idleInterval, startingAfter: idleInterval) { [weak self] in
            guard let self else { return }
            self.sendTracked(self.control(IcomPacket.Kind.data))
        }
    }

    private func handlePing(_ b: [UInt8]) {
        if b[IcomPacket.Ping.reply] == 0x00 {
            send(IcomPacket.pingReply(to: b, ids: ids))            // radio pinged us
        } else if b.le16(IcomPacket.Header.seq) == pingSeq {
            pingSeq &+= 1                                            // reply to our ping
        }
    }

    private func stopTimers() {
        helloTimer?.cancel(); helloTimer = nil
        pingTimer?.cancel(); pingTimer = nil
        idleTimer?.cancel(); idleTimer = nil
    }

    private static func millisecondsToday() -> UInt32 {
        let now = Date()
        let ms = now.timeIntervalSince(Calendar.current.startOfDay(for: now)) * 1000
        return UInt32(max(0, ms))
    }
}
