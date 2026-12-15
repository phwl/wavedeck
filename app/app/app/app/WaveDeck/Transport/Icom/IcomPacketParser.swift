// TRANSPORT LAYER
// Typed views of incoming packets. Each initialiser returns nil if the bytes
// are not that kind of packet. Pure functions: no sockets, no state.

import Foundation

extension IcomPacket {

    struct LoginReply {
        let error: UInt32
        let tokRequest: UInt16
        let token: UInt32
        var credentialsRejected: Bool { error == Login.badCredentials }

        init?(_ b: [UInt8]) {
            guard b.count == Size.loginReply else { return nil }
            error = b.le32(Inner.error)
            tokRequest = b.le16(Inner.tokRequest)
            token = b.le32(Inner.token)
        }
    }

    struct TokenReply {
        let requestType: UInt8
        let requestReply: UInt8
        let response: UInt32
        let tokRequest: UInt16
        let token: UInt32
        /// The radio answers our token packets with request type 0x05, reply 0x02.
        var isTokenAnswer: Bool { requestType == Request.tokenRenew && requestReply == 0x02 }
        var accepted: Bool { response == 0 }
        var rejected: Bool { response == 0xFFFF_FFFF }

        init?(_ b: [UInt8]) {
            guard b.count == Size.token else { return nil }
            requestType = b[Inner.requestType]
            requestReply = b[Inner.requestReply]
            response = b.le32(Token.response)
            tokRequest = b.le16(Inner.tokRequest)
            token = b.le32(Inner.token)
        }
    }

    /// One radio described in a capabilities packet.
    struct RadioInfo {
        let guid: [UInt8]
        let commonCap: UInt16
        let macAddress: [UInt8]
        let name: String
        let civAddress: UInt8
        var identifiesByMAC: Bool { commonCap == RadioRecord.identifiesByMAC }

        /// All radios listed in a capabilities packet, or nil if `b` is not one.
        static func list(fromCapabilities b: [UInt8]) -> [RadioInfo]? {
            let extra = b.count - Size.capabilitiesHeader
            guard extra >= Size.radioRecord, extra % Size.radioRecord == 0 else { return nil }
            var radios: [RadioInfo] = []
            var r = Size.capabilitiesHeader
            while r + Size.radioRecord <= b.count {
                radios.append(RadioInfo(
                    guid: b.slice(r + RadioRecord.guid, 16),
                    commonCap: b.le16(r + RadioRecord.commonCap),
                    macAddress: b.slice(r + RadioRecord.macAddress, 6),
                    name: b.cString(r + RadioRecord.name, length: 32),
                    civAddress: b[r + RadioRecord.civAddress]))
                r += Size.radioRecord
            }
            return radios
        }
    }

    /// The radio reports which client (if any) is using it.
    struct ConnInfoReport {
        let radioName: String
        let busy: Bool
        let computer: String
        let ipAddress: UInt32
        let seq: UInt16

        init?(_ b: [UInt8]) {
            guard b.count == Size.connInfo else { return nil }
            radioName = b.cString(ConnInfo.name, length: 32)
            busy = b.le32(ConnInfo.busy) != 0
            computer = b.cString(ConnInfo.computer, length: 16)
            ipAddress = b.le32(ConnInfo.ipAddress)
            seq = b.le16(Header.seq)
        }
    }

    /// Answer to a stream request: either an error or the radio's stream ports.
    struct StreamStatus {
        let error: UInt32
        let disconnected: Bool
        let civPort: UInt16
        let audioPort: UInt16
        var failed: Bool { error == 0xFFFF_FFFF }

        init?(_ b: [UInt8]) {
            guard b.count == Size.status else { return nil }
            error = b.le32(Inner.error)
            disconnected = b[Status.disconnected] == 0x01
            civPort = b.be16(Status.civPort)
            audioPort = b.be16(Status.audioPort)
        }
    }

    /// Audio bytes carried by an audio stream packet, or nil if `b` is not one.
    static func audioPayload(_ b: [UInt8]) -> [UInt8]? {
        guard b.count >= 0x20, b.le16(Header.type) != Kind.retransmit else { return nil }
        return Array(b[Size.audioHeader...])
    }

    /// CI-V bytes carried by a CI-V stream data packet, or nil if `b` is not one.
    static func civPayload(_ b: [UInt8]) -> [UInt8]? {
        guard b.count > Size.civHeader else { return nil }
        let length = Int(b.le16(CIV.dataLength))
        guard Size.civHeader + length == b.count else { return nil }
        return Array(b[Size.civHeader...])
    }
}
