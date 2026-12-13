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
//   Audio stream (UDP 50003)
//     handshake, then keepalives. wfview always opens it alongside CI-V, and the radio
//     drops the session within seconds if it never connects. The audio itself is
//     discarded for now (see RadioLink: an audio channel will be added there).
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
        // A fresh pair of local ports for each connection, so packets from an old
        // session the radio has not closed yet cannot reach this one.
        var localCIVPort = UInt16.random(in: 50100...54999)
        var localAudioPort = UInt16.random(in: 55000...59999)
        var audio = IcomPacket.AudioOptions()
        var logPackets = false                  // true: print packets to the Xcode / Playgrounds console
    }

    var onStateChange: (@Sendable (LinkState) -> Void)?
    var onCIVData: (@Sendable ([UInt8]) -> Void)?
    var onAudio: (@Sendable (LinkAudio) -> Void)?

    private let settings: Settings
    private let queue = DispatchQueue(label: "ic705.link")

    private var control: IcomUDPStream?
    private var civ: IcomUDPStream?
    private var audio: IcomUDPStream?

    // Login state
    private var innerSeq: UInt16 = 0x30           // wfview starts here (authSeq = 0x30)
    private var tokRequest = UInt16.random(in: 1...0xFFFE)
    private var token: UInt32 = 0
    private var loggedIn = false
    private var radio: IcomPacket.RadioInfo?
    private var radioFree = false
    private var streamRequested = false
    private var streamOpened = false

    // CI-V stream state
    private var civSeq: UInt16 = 0
    private var audioSeq: UInt16 = 0
    private var pendingTransmitBytes: [UInt8] = []
    private let transmitChunkBytes = 320            // 20 ms of 16-bit mono at 8 kHz
    // Transmit pacing. Microphone audio arrives in irregular blocks (often 100 ms at a time,
    // and via the main thread), but the radio plays from a short buffer, so packets are sent
    // on a steady 20 ms clock from a small reserve instead of in bursts.
    private var txPacer: DispatchSourceTimer?
    private var txPacing = false                    // reserve reached, packets going out
    private var txPaceStart = DispatchTime.now()
    private var txPacketsPaced = 0
    private var txIdleTicks = 0
    private static let txPacketInterval = 0.02      // seconds per packet
    private static let txReservePackets = 4         // 80 ms gathered before sending starts
    private static let txMaxBacklogPackets = 12     // older audio beyond 240 ms is dropped
    // Transmit audio statistics, printed once a second while audio is being sent.
    private var txStatsStart = Date()
    private var txStatsSamples = 0
    private var txStatsPackets = 0
    private var txStatsResends = 0
    /// Set to true to print transmit audio rate and level once a second (for debugging).
    private static let logTransmitAudio = false
    private var txStatsSumSquares: Double = 0
    private var txStatsPeak: Float = 0
    private var lastCIVData = Date.distantPast

    private var tokenRenewTimer: DispatchSourceTimer?
    private var requestFallbackTimer: DispatchSourceTimer?
    private var openRetryTimer: DispatchSourceTimer?
    private var civWatchdogTimer: DispatchSourceTimer?
    private var finished = false
    private var unrecognised = "no other packets"

    // Login retries: the radio sometimes refuses or ignores a login for a short
    // time after a previous session ended uncleanly.
    private var loginAttempt = 0
    private let maxLoginAttempts = 3
    private let loginRetryDelay = 2.0
    private let loginReplyTimeout = 6.0
    private let loginResendInterval = 1.5     // re-send the same login while waiting

    init(settings: Settings) {
        var s = settings
        s.host = s.host.trimmingCharacters(in: .whitespacesAndNewlines)
        s.username = s.username.trimmingCharacters(in: .whitespacesAndNewlines)
        s.password = s.password.trimmingCharacters(in: .whitespacesAndNewlines)
        self.settings = s
    }

    /// Why the radio could never accept these credentials, or nil if they look usable.
    /// Icom IDs and passwords are at most 16 printable ASCII characters.
    static func credentialProblem(username: String, password: String) -> String? {
        func printableASCII(_ text: String) -> Bool {
            text.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value <= 0x7E }
        }
        if username.isEmpty { return "Enter the radio's Network User ID." }
        if username.count > 16 { return "The Network User ID is longer than 16 characters." }
        if password.count > 16 { return "The password is longer than 16 characters." }
        if !printableASCII(username) || !printableASCII(password) {
            return "The user ID or password contains characters the radio can't use (e.g. curly quotes or accented letters)."
        }
        return nil
    }

    // MARK: RadioLink

    func connect() {
        queue.async {
            if let problem = Self.credentialProblem(username: self.settings.username, password: self.settings.password) {
                self.finish(error: problem)
                return
            }
            self.openControlStream()
        }
    }

    func disconnect() {
        queue.async { self.finish(error: nil) }
    }

    var transmitSampleRate: Double { Double(settings.audio.txSampleRate) }

    func sendAudio(_ audio: LinkAudio) {
        guard settings.audio.txEnabled, !audio.samples.isEmpty else { return }
        queue.async {
            guard let stream = self.audio, stream.isReady else { return }
            self.pendingTransmitBytes += Self.encode(audio.samples, codec: self.settings.audio.txCodec)
            if self.txPacer == nil {
                self.txPacing = false
                self.txIdleTicks = 0
                self.txPacer = makeRepeatingTimer(queue: self.queue, every: Self.txPacketInterval) { [weak self] in
                    self?.paceTransmit()
                }
            }
            guard Self.logTransmitAudio else { return }
            self.txStatsSamples += audio.samples.count
            for s in audio.samples {
                self.txStatsSumSquares += Double(s * s)
                self.txStatsPeak = max(self.txStatsPeak, abs(s))
            }
            let elapsed = Date().timeIntervalSince(self.txStatsStart)
            if elapsed >= 1 {
                if elapsed < 3 {                     // skip the first line after a pause
                    let resends = stream.resendRequests - self.txStatsResends
                    let rms = (self.txStatsSumSquares / Double(max(self.txStatsSamples, 1))).squareRoot()
                    let dB = { (x: Double) in x > 0 ? 20 * log10(x) : -120 }
                    print(String(format: "[TX audio] %.0f samples/s, %.0f packets/s, level %.0f dBFS rms / %.0f dBFS peak, %d resend requests",
                                 Double(self.txStatsSamples) / elapsed,
                                 Double(self.txStatsPackets) / elapsed,
                                 dB(rms), dB(Double(self.txStatsPeak)), resends))
                }
                self.txStatsStart = Date()
                self.txStatsSamples = 0
                self.txStatsPackets = 0
                self.txStatsResends = stream.resendRequests
                self.txStatsSumSquares = 0
                self.txStatsPeak = 0
            }
        }
    }

    private var transmitChunk: Int {
        settings.audio.txCodec == IcomPacket.Audio.codecPCM16 ? transmitChunkBytes : transmitChunkBytes / 2
    }

    /// Runs every 20 ms on the link queue while transmit audio is flowing: sends the packets
    /// that are due since pacing began, so that timer jitter does not change the rate.
    private func paceTransmit() {
        guard let stream = audio, stream.isReady else { stopPacer(); return }
        let chunk = transmitChunk
        let queued = pendingTransmitBytes.count / chunk
        if !txPacing {
            guard queued >= Self.txReservePackets else {
                // Nothing more arriving (PTT released): stop after half a second of silence.
                if queued == 0 {
                    txIdleTicks += 1
                    if txIdleTicks > 25 { stopPacer() }
                }
                return
            }
            txPacing = true
            txPaceStart = .now()
            txPacketsPaced = 0
        }
        txIdleTicks = 0
        // Keep the delay bounded if audio arrives faster than it is sent.
        if queued > Self.txMaxBacklogPackets {
            pendingTransmitBytes.removeFirst((queued - Self.txReservePackets) * chunk)
        }
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - txPaceStart.uptimeNanoseconds) / 1e9
        var due = Int(elapsed / Self.txPacketInterval) + 1 - txPacketsPaced
        if due > 3 {                    // the timer was held up: restart the clock, no burst
            txPaceStart = .now()
            txPacketsPaced = 0
            due = 1
        }
        while due > 0 {
            guard pendingTransmitBytes.count >= chunk else {
                txPacing = false        // ran dry: gather the reserve again
                return
            }
            let bytes = Array(pendingTransmitBytes.prefix(chunk))
            pendingTransmitBytes.removeFirst(chunk)
            stream.sendTracked(IcomPacket.audioData(bytes, audioSeq: audioSeq, ids: stream.ids))
            audioSeq &+= 1
            txPacketsPaced += 1
            txStatsPackets += 1
            due -= 1
        }
    }

    private func stopPacer() {
        txPacer?.cancel()
        txPacer = nil
        txPacing = false
        txIdleTicks = 0
        pendingTransmitBytes.removeAll()
    }

    /// -1...1 samples to the radio's PCM format.
    private static func encode(_ samples: [Float], codec: UInt8) -> [UInt8] {
        if codec == IcomPacket.Audio.codecPCM8 {
            return samples.map { UInt8(clamping: Int((max(-1, min(1, $0)) * 127).rounded()) + 128) }
        }
        var out = [UInt8](repeating: 0, count: samples.count * 2)
        for (i, s) in samples.enumerated() {
            let v = UInt16(bitPattern: Int16(clamping: Int((max(-1, min(1, s)) * 32767).rounded())))
            out[2 * i] = UInt8(truncatingIfNeeded: v)
            out[2 * i + 1] = UInt8(truncatingIfNeeded: v >> 8)
        }
        return out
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
        s.logPackets = settings.logPackets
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
        loginAttempt += 1
        let attempt = loginAttempt
        if settings.logPackets {
            // Lengths only, never the password itself: shows up stray characters.
            print("[Control] login attempt \(attempt): user ID \(settings.username.count) chars, password \(settings.password.count) chars")
        }
        control.sendTracked(IcomPacket.login(header: innerHeader(IcomPacket.Request.login),
                                             ids: control.ids,
                                             username: settings.username,
                                             password: settings.password,
                                             clientName: settings.clientName))
        // The login or its reply can be lost on Wi-Fi: re-send the identical packet
        // (same sequence number) a few times before giving up on this attempt.
        var delay = loginResendInterval
        while delay < loginReplyTimeout {
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, attempt == self.loginAttempt, !self.loggedIn, !self.finished else { return }
                self.control?.resendLastLogin()
            }
            delay += loginResendInterval
        }
        step(attempt == 1 ? "Logging in…" : "Logging in (attempt \(attempt) of \(maxLoginAttempts))…")
        queue.asyncAfter(deadline: .now() + loginReplyTimeout) { [weak self] in
            guard let self, attempt == self.loginAttempt, !self.loggedIn, !self.finished else { return }
            self.retryLogin(because: "No reply to login (\(self.unrecognised))")
        }
    }

    /// Starts the login again on a fresh control stream, or gives up after maxLoginAttempts.
    private func retryLogin(because reason: String) {
        guard loginAttempt < maxLoginAttempts else {
            finish(error: "\(reason) after \(maxLoginAttempts) attempts. Check Network Control is ON, the Network User1 ID and password on the radio, and that no other app is connected.")
            return
        }
        step("\(reason). Retrying…")
        control?.close()                         // tells the radio this session is over
        control = nil
        innerSeq = 0x30
        tokRequest = UInt16.random(in: 1...0xFFFE)
        token = 0
        unrecognised = "no other packets"
        queue.asyncAfter(deadline: .now() + loginRetryDelay) { [weak self] in
            guard let self, !self.finished else { return }
            self.openControlStream()
        }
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
        } else {
            unrecognised = "last unrecognised packet: \(b.count) bytes, type \(b.le16(IcomPacket.Header.type))"
        }
    }

    private func handleLoginReply(_ reply: IcomPacket.LoginReply) {
        guard !loggedIn, reply.tokRequest == tokRequest else { return }   // ignore replies to older attempts
        if reply.credentialsRejected {
            retryLogin(because: "The radio refused the user ID or password")
            return
        }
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
            openAudioStream(port: status.audioPort != 0 ? status.audioPort : IcomPacket.Port.audio)
        }
    }

    // MARK: CI-V stream

    private func openCIVStream(port: UInt16) {
        let s = IcomUDPStream(label: "CI-V", host: settings.host, port: port,
                              localPort: settings.localCIVPort, queue: queue)
        s.logPackets = settings.logPackets
        s.onReady = { [weak self] in self?.civStreamReady() }
        s.onPacket = { [weak self] b in self?.handleCIVPacket(b) }
        s.onNotice = { [weak self] m in self?.step(m) }
        s.onFailure = { [weak self] m in self?.finish(error: m) }
        civ = s
        step("Opening CI-V stream…")
        s.start()
    }

    // MARK: Audio stream

    private func openAudioStream(port: UInt16) {
        let s = IcomUDPStream(label: "Audio", host: settings.host, port: port,
                              localPort: settings.localAudioPort, queue: queue)
        s.logPackets = false                    // audio packets would flood the console
        s.onPacket = { [weak self] b in self?.handleAudioPacket(b) }
        s.onNotice = { [weak self] m in self?.step(m) }
        s.onFailure = { [weak self] m in self?.finish(error: m) }
        audio = s
        s.start()
    }

    /// Turns the radio's audio bytes into samples for onAudio.
    private func handleAudioPacket(_ b: [UInt8]) {
        guard let onAudio, let pcm = IcomPacket.audioPayload(b) else { return }
        let samples: [Float]
        switch settings.audio.rxCodec {
        case IcomPacket.Audio.codecPCM16:
            let count = pcm.count / 2
            var out = [Float](repeating: 0, count: count)
            for i in 0..<count {
                let raw = UInt16(pcm[2 * i]) | (UInt16(pcm[2 * i + 1]) << 8)
                out[i] = Float(Int16(bitPattern: raw)) / 32768
            }
            samples = out
        case IcomPacket.Audio.codecPCM8:
            samples = pcm.map { (Float($0) - 128) / 128 }
        default:
            return                              // µ-law and Opus are not decoded yet
        }
        onAudio(LinkAudio(samples: samples, sampleRate: Double(settings.audio.rxSampleRate)))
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
        for t in [tokenRenewTimer, requestFallbackTimer, openRetryTimer, civWatchdogTimer, txPacer] { t?.cancel() }
        txPacer = nil

        if let civ {
            if civ.isReady { sendOpenClose(open: false) }
            civ.close()
        }
        audio?.close()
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
