// TRANSPORT LAYER
// Functions that build outgoing packets. They are pure: no sockets, no state.

import Foundation

extension IcomPacket {

    /// The two stream ids that go in every header.
    struct StreamIDs {
        var mine: UInt32
        var remote: UInt32
    }

    /// Values for the shared header of control-stream packets.
    struct InnerHeader {
        var requestType: UInt8
        var innerSeq: UInt16
        var tokRequest: UInt16
        var token: UInt32
    }

    /// Audio settings sent in the stream request. Audio is always 16-bit PCM mono in both
    /// directions (IcomAudioPCM); the radio's other codecs are not used.
    struct AudioOptions {
        var rxEnabled = true
        let rxCodec = Audio.codecPCM16
        var rxSampleRate: UInt32 = 16000       // 16000 (default) or 8000, chosen in RadioStore
        var txEnabled = true               // needed for transmit audio; the radio only sends on PTT
        let txCodec = Audio.codecPCM16
        var txSampleRate: UInt32 = 8000        // the transmitter passes under 3 kHz, so 8 kHz loses nothing
        var txBufferMs: UInt32 = 150
    }

    // MARK: Any stream

    static func blank(size: Int, type: UInt16 = Kind.data, ids: StreamIDs) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: size)
        b.putLE32(UInt32(size), at: Header.length)
        b.putLE16(type, at: Header.type)
        b.putLE32(ids.mine, at: Header.sentId)
        b.putLE32(ids.remote, at: Header.rcvdId)
        return b
    }

    static func control(type: UInt16, seq: UInt16, ids: StreamIDs) -> [UInt8] {
        var b = blank(size: Size.control, type: type, ids: ids)
        b.putLE16(seq, at: Header.seq)
        return b
    }

    static func ping(seq: UInt16, time: UInt32, ids: StreamIDs) -> [UInt8] {
        var b = blank(size: Size.ping, type: Kind.ping, ids: ids)
        b.putLE16(seq, at: Header.seq)
        b[Ping.reply] = 0x00
        b.putLE32(time, at: Ping.time)
        return b
    }

    /// Answer to a ping from the radio: same seq and time, reply flag set.
    static func pingReply(to request: [UInt8], ids: StreamIDs) -> [UInt8] {
        var b = request
        b.putLE32(ids.mine, at: Header.sentId)
        b.putLE32(ids.remote, at: Header.rcvdId)
        b[Ping.reply] = 0x01
        return b
    }

    // MARK: Control stream

    static func inner(size: Int, header h: InnerHeader, ids: StreamIDs) -> [UInt8] {
        var b = blank(size: size, ids: ids)
        b.putBE32(UInt32(size - 0x10), at: Inner.payloadSize)
        b[Inner.requestReply] = 0x01
        b[Inner.requestType] = h.requestType
        b.putBE16(h.innerSeq, at: Inner.innerSeq)
        b.putLE16(h.tokRequest, at: Inner.tokRequest)
        b.putLE32(h.token, at: Inner.token)
        return b
    }

    static func login(header: InnerHeader, ids: StreamIDs,
                      username: String, password: String, clientName: String) -> [UInt8] {
        var b = inner(size: Size.login, header: header, ids: ids)
        b.putBytes(IcomPasscode.encode(username), at: Login.username, max: 16)
        b.putBytes(IcomPasscode.encode(password), at: Login.password, max: 16)
        b.putBytes(Array(clientName.utf8), at: Login.clientName, max: 16)
        return b
    }

    static func token(header: InnerHeader, ids: StreamIDs) -> [UInt8] {
        var b = inner(size: Size.token, header: header, ids: ids)
        b.putBE16(0x0798, at: Token.resetCap)
        return b
    }

    static func streamRequest(header: InnerHeader, ids: StreamIDs, radio: RadioInfo,
                              username: String, localCIVPort: UInt16, localAudioPort: UInt16,
                              audio: AudioOptions) -> [UInt8] {
        var b = inner(size: Size.connInfo, header: header, ids: ids)
        if radio.identifiesByMAC {
            b.putLE16(RadioRecord.identifiesByMAC, at: Inner.commonCap)
            b.putBytes(radio.macAddress, at: Inner.macAddress, max: 6)
        } else {
            b.putBytes(radio.guid, at: Inner.guid, max: 16)
        }
        b.putBytes(Array(radio.name.utf8), at: ConnInfo.name, max: 32)
        b.putBytes(IcomPasscode.encode(username), at: ConnInfo.username, max: 16)
        b[ConnInfo.rxEnable] = audio.rxEnabled ? 1 : 0
        b[ConnInfo.txEnable] = audio.txEnabled ? 1 : 0
        b[ConnInfo.rxCodec] = audio.rxCodec
        b[ConnInfo.txCodec] = audio.txCodec
        b.putBE32(audio.rxSampleRate, at: ConnInfo.rxSampleRate)
        b.putBE32(audio.txSampleRate, at: ConnInfo.txSampleRate)
        b.putBE32(UInt32(localCIVPort), at: ConnInfo.civPort)
        b.putBE32(UInt32(localAudioPort), at: ConnInfo.audioPort)
        b.putBE32(audio.txBufferMs, at: ConnInfo.txBuffer)
        b[ConnInfo.convert] = 0x01
        return b
    }

    // MARK: CI-V stream

    static func openClose(open: Bool, civSeq: UInt16, ids: StreamIDs) -> [UInt8] {
        var b = blank(size: Size.openClose, ids: ids)
        b.putLE16(0x01C0, at: CIV.openCloseCode)
        b.putBE16(civSeq, at: CIV.civSeq)
        b[CIV.openCloseMagic] = open ? 0x04 : 0x00
        return b
    }

    /// One transmit audio packet. Layout from wfview's icomUdpAudio::receiveAudioData.
    static func audioData(_ samples: [UInt8], audioSeq: UInt16, ids: StreamIDs) -> [UInt8] {
        var b = blank(size: Size.audioHeader + samples.count, ids: ids)
        b.putLE16(samples.count == 0xA0 ? 0x9781 : 0x0080, at: Audio.ident)
        b.putBE16(audioSeq, at: Audio.sendSeq)
        b.putBE16(UInt16(samples.count), at: Audio.dataLength)
        b.replaceSubrange(Size.audioHeader..<b.count, with: samples)
        return b
    }

    /// Wraps one complete CI-V frame (FE FE ... FD) for the CI-V stream.
    static func civData(_ civBytes: [UInt8], civSeq: UInt16, ids: StreamIDs) -> [UInt8] {
        var b = blank(size: Size.civHeader + civBytes.count, ids: ids)
        b[CIV.reply] = 0xC1
        b.putLE16(UInt16(civBytes.count), at: CIV.dataLength)
        b.putBE16(civSeq, at: CIV.civSeq)
        b.replaceSubrange(Size.civHeader..<b.count, with: civBytes)
        return b
    }
}
