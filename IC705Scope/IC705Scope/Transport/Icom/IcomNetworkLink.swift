// TRANSPORT LAYER
//
// A RadioLink over Wi-Fi using Icom's network (RS-BA1) protocol.
// It knows how to log in and carry CI-V bytes. It knows nothing about what
// those bytes mean: that is the CI-V layer's job.
//
// Connection sequence
//   Control stream (UDP 50001)
//     handshake -> login -> login reply (token) -> token ack
//     -> capabilities (radio name, CI-V address, GUID/MAC)
//     -> conninfo "not busy" -> stream request -> status (radio's CI-V port)
//   CI-V stream (UDP 50002)
//     handshake -> "open" (repeated every 0.1 s until CI-V data arrives) -> connected
//
// All state lives on a private serial queue.

import Foundation

final class IcomNetworkLink: RadioLink, @unchecked Sendable {

    struct Settings {
        var host: String
        var username: String
        var password: String
        var clientName = "iPad"                 // shown on the radio, max 16 chars
        var controlPort = IcomPacket.Port.control
        var localCIVPort: UInt16 = 50102
        var localAudioPort: UInt16 = 50103
        var audio = IcomPacket.AudioOptions()
    }

    var onStateChange: (@Sendable (LinkState) -> Void)?
    var onCIVData: (@Sendable ([UInt8]) -> Void)?

    private let settings: Settings
    private let queue = DispatchQueue(label: "ic705.link")

    private var control: IcomUDPStream?
    private var civ: IcomUDPStream?

    // Login state
    private var innerSeq: UInt16 = 0
    private var tokRequest = UInt16.random(in: 1...0xFFFE)
    private var token: UInt32 = 0
    private var loggedIn = false
    private var radio: IcomPacket.RadioInfo?
    private var radioFree = false
    private var streamRequested = false
    private var streamOpened = false

    // CI-V stream state
    private var civSeq: UInt16 = 0
    private var lastCIVData = Date.distantPast

    private var tokenRenewTimer: DispatchSourceTimer?
    private var requestFallbackTimer: DispatchSourceTimer?
    private var openRetryTimer: DispatchSourceTimer?
    private var civWatchdogTimer: DispatchSourceTimer?
    private var finished = false

    init(settings: Settings) {
        self.settings = settings
    }

    // MARK: RadioLink

    func connect() {
        queue.async { self.openControlStream() }
    }

    func disconnect() {
        queue.async { self.finish(error: nil) }
    }

    func sendCIV(_ civFrame: [UInt8]) {
        queue.async {
            guard let civ = self.civ, civ.isReady else { return }
            civ.sendTracked(IcomPacket.civData(civFrame, civSeq: self.nextCIVSeq(), ids: civ.ids))
        }
    }

    // MARK: State reporting

    private func report(_ state: LinkState) {
        onStateChange?(state)
    }

    private func step(_ text: String) {
        report(.connecting(step: text))
    }

    // MARK: Control stream

    private func openControlStream() {
        let s = IcomUDPStream(label: "Control", host: settings.host, port: settings.controlPort, queue: queue)
        s.onReady = { [weak self] in self?.sendLogin() }
        s.onPacket = { [weak self] b in self?.handleControlPacket(b) }
        s.onNotice = { [weak self] m in self?.step(m) }
        s.onFailure = { [weak self] m in self?.finish(error: m) }
        control = s
        step("Contacting \(settings.host)…")
        s.start()
    }

    private func innerHeader(_ requestType: UInt8) -> IcomPacket.InnerHeader {
        defer { innerSeq &+= 1 }
        return .init(requestType: requestType, innerSeq: innerSeq, tokRequest: tokRequest, token: token)
    }

    private func sendLogin() {
        guard let control else { return }
        control.sendTracked(IcomPacket.login(header: innerHeader(IcomPacket.Request.login),
                                             ids: control.ids,
                                             username: settings.username,
                                             password: settings.password,
                                             clientName: settings.clientName))
        step("Logging in…")
    }

    private func sendToken(_ requestType: UInt8) {
        guard let control else { return }
        control.sendTracked(IcomPacket.token(header: innerHeader(requestType), ids: control.ids))
    }

    private func handleControlPacket(_ b: [UInt8]) {
        if let reply = IcomPacket.LoginReply(b) {
            handleLoginReply(reply)
        } else if let reply = IcomPacket.TokenReply(b) {
            handleTokenReply(reply)
        } else if let status = IcomPacket.StreamStatus(b) {
            handleStreamStatus(status)
        } else if let report = IcomPacket.ConnInfoReport(b) {
            handleConnInfo(report)
        } else if let radios = IcomPacket.RadioInfo.list(fromCapabilities: b), let first = radios.first {
            handleCapabilities(first)
        }
    }

    private func handleLoginReply(_ reply: IcomPacket.LoginReply) {
        if reply.credentialsRejected {
            finish(error: "Login refused: check the Network User ID and password set on the radio.")
            return
        }
        guard !loggedIn, reply.tokRequest == tokRequest else { return }
        token = reply.token
        loggedIn = true
        sendToken(IcomPacket.Request.tokenAck)
        tokenRenewTimer = makeRepeatingTimer(queue: queue, every: 60, startingAfter: 60) { [weak self] in
            self?.sendToken(IcomPacket.Request.tokenRenew)
        }
        step("Logged in, waiting for radio details…")
    }

    private func handleTokenReply(_ reply: IcomPacket.TokenReply) {
        guard reply.isTokenAnswer else { return }
        if reply.accepted {
            requestStreamsIfReady()
        } else if reply.rejected {
            // The radio replaced our token: adopt the new one and ask for the streams again.
            tokRequest = reply.tokRequest
            token = reply.token
            if radio != nil && !streamOpened { requestStreams() }
        }
    }

    private func handleCapabilities(_ info: IcomPacket.RadioInfo) {
        guard radio == nil else { return }
        radio = info
        if radioFree {
            requestStreamsIfReady()
        } else {
            // wfview waits for a "not busy" conninfo packet; don't wait forever.
            requestFallbackTimer = makeRepeatingTimer(queue: queue, every: 100, startingAfter: 2) { [weak self] in
                self?.requestStreamsIfReady()
            }
        }
    }

    private func handleConnInfo(_ report: IcomPacket.ConnInfoReport) {
        guard !streamOpened else { return }
        if !report.busy {
            radioFree = true
            requestStreamsIfReady()
        } else if report.ipAddress != 0 && !report.computer.isEmpty && report.computer != settings.clientName {
            step("\(report.radioName.isEmpty ? "Radio" : report.radioName) is in use by \(report.computer)")
            if let control { control.send(control.control(IcomPacket.Kind.data, seq: report.seq)) }
        }
    }

    private func requestStreamsIfReady() {
        guard loggedIn, radio != nil, !streamRequested else { return }
        requestStreams()
    }

    private func requestStreams() {
        guard let control, let radio else { return }
        streamRequested = true
        requestFallbackTimer?.cancel()
        requestFallbackTimer = nil
        control.sendTracked(IcomPacket.streamRequest(header: innerHeader(IcomPacket.Request.streamRequest),
                                                     ids: control.ids,
                                                     radio: radio,
                                                     username: settings.username,
                                                     localCIVPort: settings.localCIVPort,
                                                     localAudioPort: settings.localAudioPort,
                                                     audio: settings.audio))
        step("Requesting CI-V stream…")
    }

    private func handleStreamStatus(_ status: IcomPacket.StreamStatus) {
        if status.failed && !streamOpened {
            finish(error: "Connection failed. Wait a few minutes or restart the radio, and check no other app (wfview, RS-BA1, SDR-Control) is connected.")
        } else if status.error == 0 && status.disconnected {
            finish(error: "The radio closed the connection.")
        } else if status.civPort != 0 && civ == nil {
            streamOpened = true
            openCIVStream(port: status.civPort)
        }
    }

    // MARK: CI-V stream

    private func openCIVStream(port: UInt16) {
        let s = IcomUDPStream(label: "CI-V", host: settings.host, port: port,
                              localPort: settings.localCIVPort, queue: queue)
        s.onReady = { [weak self] in self?.civStreamReady() }
        s.onPacket = { [weak self] b in self?.handleCIVPacket(b) }
        s.onNotice = { [weak self] m in self?.step(m) }
        s.onFailure = { [weak self] m in self?.finish(error: m) }
        civ = s
        step("Opening CI-V stream…")
        s.start()
    }

    private func civStreamReady() {
        startOpenRetries()
        lastCIVData = Date()
        // Like wfview: if CI-V data stops for 2 s, start sending "open" again.
        civWatchdogTimer = makeRepeatingTimer(queue: queue, every: 0.5, startingAfter: 2) { [weak self] in
            guard let self else { return }
            if Date().timeIntervalSince(self.lastCIVData) > 2 && self.openRetryTimer == nil {
                self.startOpenRetries()
            }
        }
        report(.connected(radioName: radio?.name ?? "", civAddress: radio?.civAddress ?? 0xA4))
    }

    private func startOpenRetries() {
        sendOpenClose(open: true)
        openRetryTimer?.cancel()
        openRetryTimer = makeRepeatingTimer(queue: queue, every: 0.1, startingAfter: 0.1) { [weak self] in
            self?.sendOpenClose(open: true)
        }
    }

    private func sendOpenClose(open: Bool) {
        guard let civ else { return }
        civ.sendTracked(IcomPacket.openClose(open: open, civSeq: nextCIVSeq(), ids: civ.ids))
    }

    private func nextCIVSeq() -> UInt16 {
        defer { civSeq &+= 1 }
        return civSeq
    }

    private func handleCIVPacket(_ b: [UInt8]) {
        guard let payload = IcomPacket.civPayload(b) else { return }
        lastCIVData = Date()
        openRetryTimer?.cancel()
        openRetryTimer = nil
        onCIVData?(payload)
    }

    // MARK: Teardown

    private func finish(error: String?) {
        guard !finished else { return }
        finished = true
        for t in [tokenRenewTimer, requestFallbackTimer, openRetryTimer, civWatchdogTimer] { t?.cancel() }

        if let civ {
            if civ.isReady { sendOpenClose(open: false) }
            civ.close()
        }
        if let control {
            if loggedIn { sendToken(IcomPacket.Request.tokenRelease) }
            control.close()
        }
        if let error {
            report(.failed(reason: error))
        } else {
            report(.idle)
        }
    }
}
