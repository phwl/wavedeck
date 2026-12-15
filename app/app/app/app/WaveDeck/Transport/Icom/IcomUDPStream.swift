// TRANSPORT LAYER
//
// One UDP stream of Icom's network protocol (control, CI-V or audio).
// Handles what every stream has in common, so IcomNetworkLink never has to:
//
//   client -> "are you there"   radio -> "I am here"   (gives the radio's stream id)
//   client -> "are you ready"   radio -> "I am ready"  -> onReady
//   then: pings every 0.5 s, idle packets when quiet, re-sending packets the radio
//   missed, and asking the radio to re-send packets we missed (every 0.1 s, up to 4 tries).
//
// Anything else the radio sends is passed to onPacket.
// All work happens on the queue given to init; callbacks fire on that queue.

import Foundation
import Network

final class IcomUDPStream: @unchecked Sendable {

    let label: String
    private(set) var ids: IcomPacket.StreamIDs
    private(set) var isReady = false
    /// Packets the radio has asked us to send again (for diagnostics).
    private(set) var resendRequests = 0
    var logPackets = false

    var onReady: (() -> Void)?
    var onPacket: (([UInt8]) -> Void)?
    /// Sequence number of each idle packet received once the stream is ready (used by the
    /// audio stream, whose reorder buffer must not wait for audio that will never come).
    var onIdle: ((UInt16) -> Void)?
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
    private var lastSent = Date.distantPast
    private var lastSendError = ""

    // Packets we missed from the radio: sequence number -> requests made so far.
    private var highestReceivedSeq: UInt16?
    private var missingSeqs: [UInt16: Int] = [:]
    private let maxMissing = 50               // more than this: give up and start afresh
    private let maxRequestsPerPacket = 4
    private let missingCheckInterval = 0.1
    private var missingTimer: DispatchSourceTimer?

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
                self.setIdFromLocalAddress()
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

    /// Re-sends the most recent login packet unchanged (same sequence number).
    func resendLastLogin() {
        guard let seq = sentOrder.last(where: { sentHistory[$0]?.count == IcomPacket.Size.login }),
              let packet = sentHistory[seq] else { return }
        log("re-sending login (seq \(seq))")
        send(packet)
    }

    func send(_ b: [UInt8]) {
        lastSent = Date()
        if logPackets && b.count != IcomPacket.Size.control && b.count != IcomPacket.Size.ping {
            log("→ \(Self.describe(b))")
        }
        connection.send(content: Data(b), completion: .contentProcessed { [weak self] error in
            if let error { self?.reportSendError(error) }
        })
    }

    /// Turns socket errors into one readable status line (reported once per kind of error).
    private func reportSendError(_ error: NWError) {
        let text: String
        if case .posix(let code) = error, code == .EHOSTDOWN || code == .EHOSTUNREACH || code == .ENETUNREACH {
            text = "\(label): can't reach the radio (\(error.localizedDescription)). Check the IP address, that the radio is on the same Wi-Fi, and Local Network permission."
        } else {
            text = "\(label): send failed (\(error.localizedDescription))"
        }
        guard text != lastSendError else { return }
        lastSendError = text
        log(text)
        onNotice?(text)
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
        if logPackets && b.count != IcomPacket.Size.ping
            && !(b.count == IcomPacket.Size.control && b.le16(IcomPacket.Header.type) == IcomPacket.Kind.data) {
            log("← \(Self.describe(b))")
        }
        let type = b.le16(IcomPacket.Header.type)
        let seq = b.le16(IcomPacket.Header.seq)
        if isReady && type == IcomPacket.Kind.data && seq != 0 && b.count != IcomPacket.Size.ping {
            trackReceived(seq)
        }

        if b.count == IcomPacket.Size.control {
            handleControl(type: type, seq: seq, packet: b)
        } else if type == IcomPacket.Kind.retransmit {
            // List of sequence numbers to re-send.
            var requested = Set<UInt16>()
            var i = IcomPacket.Size.control
            while i + 1 < b.count {
                let seq = b.le16(i)
                if requested.insert(seq).inserted { retransmit(seq) }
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
            // The radio numbers its packets from 1. Starting at 0 means a lost first
            // packet (often the login reply) is noticed and requested again.
            highestReceivedSeq = 0
            onReady?()
        case IcomPacket.Kind.retransmit:
            retransmit(seq)
        case IcomPacket.Kind.disconnect:
            onFailure?("\(label): radio closed the stream")
        default:                                             // idle
            if isReady && type == IcomPacket.Kind.data && seq != 0 { onIdle?(seq) }
        }
    }

    private func retransmit(_ seq: UInt16) {
        resendRequests += 1
        if let p = sentHistory[seq] {
            send(p)
        } else {
            send(control(IcomPacket.Kind.data, seq: seq))    // fill the gap with an idle
        }
    }

    // MARK: Handshake and keepalive

    /// wfview's stream id: last two bytes of our IPv4 address, then our local port.
    private func setIdFromLocalAddress() {
        guard case let .hostPort(host, port)? = connection.currentPath?.localEndpoint,
              case let .ipv4(address) = host else { return }
        let ip = [UInt8](address.rawValue)
        guard ip.count == 4 else { return }
        ids.mine = (UInt32(ip[2]) << 24) | (UInt32(ip[3]) << 16) | UInt32(port.rawValue)
        log("local \(ip.map { String($0) }.joined(separator: ".")):\(port.rawValue), id \(String(format: "%08X", ids.mine))")
    }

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
        missingTimer = makeRepeatingTimer(queue: queue, every: missingCheckInterval) { [weak self] in
            self?.requestMissing()
        }
        idleTimer = makeRepeatingTimer(queue: queue, every: idleInterval, startingAfter: idleInterval) { [weak self] in
            guard let self else { return }
            // Like wfview: only when nothing else has been sent for a while.
            if Date().timeIntervalSince(self.lastSent) >= self.idleInterval {
                self.sendTracked(self.control(IcomPacket.Kind.data))
            }
        }
    }

    private func handlePing(_ b: [UInt8]) {
        if b[IcomPacket.Ping.reply] == 0x00 {
            send(IcomPacket.pingReply(to: b, ids: ids))            // radio pinged us
        } else if b.le16(IcomPacket.Header.seq) == pingSeq {
            pingSeq &+= 1                                            // reply to our ping
        }
    }

    // MARK: Packets we missed

    private func trackReceived(_ seq: UInt16) {
        guard let highest = highestReceivedSeq else {
            highestReceivedSeq = seq
            return
        }
        let gap = Int(Int16(bitPattern: seq &- highest))      // handles wrap-around
        if gap > maxMissing || gap < -maxMissing {
            highestReceivedSeq = seq                          // big jump: start afresh
            missingSeqs.removeAll()
        } else if gap > 0 {
            var f = highest &+ 1
            var newGap = false
            while f != seq {
                if missingSeqs[f] == nil { missingSeqs[f] = 0; newGap = true }
                f &+= 1
            }
            highestReceivedSeq = seq
            // Ask at once rather than at the next check: received audio waits only a quarter
            // of a second for the copy (AudioReorderBuffer). Later requests follow every 0.1 s.
            if newGap { requestMissing() }
        } else {
            missingSeqs[seq] = nil                            // a late or re-sent packet arrived
        }
    }

    private func requestMissing() {
        guard !missingSeqs.isEmpty else { return }
        if missingSeqs.count > maxMissing {
            log("too many missing packets (\(missingSeqs.count)), giving up on them")
            missingSeqs.removeAll()
            highestReceivedSeq = nil
            return
        }
        var wanted: [UInt16] = []
        for (seq, tries) in missingSeqs.sorted(by: { $0.key < $1.key }) {
            if tries < maxRequestsPerPacket {
                wanted.append(seq)
                missingSeqs[seq] = tries + 1
            } else {
                missingSeqs[seq] = nil
            }
        }
        guard !wanted.isEmpty else { return }

        if wanted.count == 1 {
            send(control(IcomPacket.Kind.retransmit, seq: wanted[0]))
        } else {
            // Same layout as wfview: header, then each sequence number twice.
            var b = IcomPacket.blank(size: IcomPacket.Size.control + wanted.count * 4,
                                     type: IcomPacket.Kind.retransmit, ids: ids)
            for (i, seq) in wanted.enumerated() {
                b.putLE16(seq, at: IcomPacket.Size.control + i * 4)
                b.putLE16(seq, at: IcomPacket.Size.control + i * 4 + 2)
            }
            send(b)
        }
    }

    private func stopTimers() {
        helloTimer?.cancel(); helloTimer = nil
        pingTimer?.cancel(); pingTimer = nil
        idleTimer?.cancel(); idleTimer = nil
        missingTimer?.cancel(); missingTimer = nil
    }

    private func log(_ text: String) {
        guard logPackets else { return }
        print("[\(label)] \(text)")
    }

    /// "0x60 bytes type 0x00: 60 00 00 00 …" (first 64 bytes).
    private static func describe(_ b: [UInt8]) -> String {
        let hex = b.prefix(64).map { String(format: "%02X", $0) }.joined(separator: " ")
        return String(format: "0x%02X bytes type 0x%02X: ", UInt32(b.count), UInt32(b.le16(IcomPacket.Header.type))) + hex + (b.count > 64 ? " …" : "")
    }

    private static func millisecondsToday() -> UInt32 {
        let now = Date()
        let ms = now.timeIntervalSince(Calendar.current.startOfDay(for: now)) * 1000
        return UInt32(max(0, ms))
    }
}
