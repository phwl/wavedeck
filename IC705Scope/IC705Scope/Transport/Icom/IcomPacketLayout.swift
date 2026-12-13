// TRANSPORT LAYER
// Every size, type code and field offset of Icom's network (RS-BA1) protocol, in one place.
// Values follow wfview's include/packettypes.h. Icom does not document this protocol.
//
// Byte order: header fields are little-endian. Fields marked (BE) are big-endian.

enum IcomPacket {

    /// Most packets are recognised by their length alone.
    enum Size {
        static let control = 0x10
        static let ping = 0x15
        static let openClose = 0x16
        static let token = 0x40
        static let status = 0x50
        static let loginReply = 0x60
        static let login = 0x80
        static let connInfo = 0x90
        static let capabilitiesHeader = 0x42   // followed by one radio record per radio
        static let radioRecord = 0x66
        static let civHeader = 0x15            // followed by CI-V bytes
        static let audioHeader = 0x18          // followed by audio samples
    }

    /// Values of the 16-bit `type` field.
    enum Kind {
        static let data: UInt16 = 0x00         // also used for idle keepalives
        static let retransmit: UInt16 = 0x01   // "please re-send sequence number(s)"
        static let areYouThere: UInt16 = 0x03
        static let iAmHere: UInt16 = 0x04
        static let disconnect: UInt16 = 0x05
        static let ready: UInt16 = 0x06        // "are you ready" and "I am ready"
        static let ping: UInt16 = 0x07
    }

    /// Values of the request-type byte in control-stream packets.
    enum Request {
        static let login: UInt8 = 0x00
        static let tokenRelease: UInt8 = 0x01
        static let tokenAck: UInt8 = 0x02
        static let streamRequest: UInt8 = 0x03
        static let tokenRenew: UInt8 = 0x05
    }

    /// Header shared by every packet.
    enum Header {
        static let length = 0x00               // UInt32: whole packet length
        static let type = 0x04                 // UInt16: see Kind
        static let seq = 0x06                  // UInt16: sequence number
        static let sentId = 0x08               // UInt32: sender's stream id
        static let rcvdId = 0x0C               // UInt32: receiver's stream id
    }

    /// Ping packets (Size.ping).
    enum Ping {
        static let reply = 0x10                // 0 = request, 1 = reply
        static let time = 0x11                 // UInt32 milliseconds
    }

    /// Header of control-stream packets after the handshake
    /// (login, token, status, capabilities, conninfo).
    enum Inner {
        static let payloadSize = 0x10          // UInt32 (BE): length - 0x10
        static let requestReply = 0x14         // 1 = request, 2 = reply
        static let requestType = 0x15          // see Request
        static let innerSeq = 0x16             // UInt16 (BE)
        static let tokRequest = 0x1A           // UInt16: random id chosen at login
        static let token = 0x1C                // UInt32: issued by the radio
        static let guid = 0x20                 // 16 bytes: radio GUID ...
        static let commonCap = 0x27            // ... or UInt16 0x8010 ...
        static let macAddress = 0x2A           // ... plus a 6-byte MAC address
        static let error = 0x30                // UInt32
    }

    enum Login {
        static let username = 0x40             // 16 bytes, passcode-encoded
        static let password = 0x50             // 16 bytes, passcode-encoded
        static let clientName = 0x60           // 16 bytes ASCII, shown on the radio
        static let badCredentials: UInt32 = 0xFEFF_FFFF   // value of Inner.error
    }

    enum Token {
        static let resetCap = 0x24             // UInt16 (BE), wfview sends 0x0798
        static let response = 0x30             // UInt32: 0 = OK, 0xFFFFFFFF = rejected
    }

    enum Status {
        static let disconnected = 0x40         // 1 = radio dropped us
        static let civPort = 0x42              // UInt16 (BE): radio's CI-V port
        static let audioPort = 0x46            // UInt16 (BE): radio's audio port
    }

    /// One radio record inside a capabilities packet.
    enum RadioRecord {
        static let guid = 0x00                 // 16 bytes
        static let commonCap = 0x07            // UInt16
        static let macAddress = 0x0A           // 6 bytes
        static let name = 0x10                 // 32 bytes ASCII
        static let civAddress = 0x52           // UInt8
        static let identifiesByMAC: UInt16 = 0x8010
    }

    /// Conninfo packets: the radio sends them to report who is connected,
    /// and the client sends one to request the CI-V and audio streams.
    enum ConnInfo {
        static let name = 0x40                 // 32 bytes ASCII radio name
        // Sent by the radio
        static let busy = 0x60                 // UInt32
        static let computer = 0x64             // 16 bytes ASCII
        static let ipAddress = 0x84            // UInt32
        // Sent by the client (stream request)
        static let username = 0x60             // 16 bytes, passcode-encoded
        static let rxEnable = 0x70
        static let txEnable = 0x71
        static let rxCodec = 0x72
        static let txCodec = 0x73
        static let rxSampleRate = 0x74         // UInt32 (BE)
        static let txSampleRate = 0x78         // UInt32 (BE)
        static let civPort = 0x7C              // UInt32 (BE): our local CI-V port
        static let audioPort = 0x80            // UInt32 (BE): our local audio port
        static let txBuffer = 0x84             // UInt32 (BE) milliseconds
        static let convert = 0x88
    }

    /// CI-V stream packets.
    enum CIV {
        static let reply = 0x10                // 0xC1 on data packets
        static let dataLength = 0x11           // UInt16: number of CI-V bytes
        static let civSeq = 0x13               // UInt16 (BE): CI-V stream sequence
        static let payload = 0x15              // CI-V bytes start here
        // Open/close packet (Size.openClose)
        static let openCloseCode = 0x10        // UInt16 0x01C0
        static let openCloseMagic = 0x15       // 0x04 = open, 0x00 = close
    }

    /// Audio stream packets (Size.audioHeader, then samples).
    enum Audio {
        static let ident = 0x10                // UInt16
        static let sendSeq = 0x12              // UInt16
        static let dataLength = 0x16           // UInt16
        static let payload = 0x18
        /// Codec values (stream request rxCodec/txCodec), from wfview.
        static let codecULaw: UInt8 = 0x01
        static let codecPCM8: UInt8 = 0x02     // unsigned 8-bit mono
        static let codecPCM16: UInt8 = 0x04    // signed 16-bit little-endian mono
    }

    /// Default UDP ports on the radio.
    enum Port {
        static let control: UInt16 = 50001
        static let civ: UInt16 = 50002
        static let audio: UInt16 = 50003
    }
}
