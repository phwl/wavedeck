// TRANSPORT LAYER — public interface
//
// How the layers above reach the radio. A link carries bytes; it does not know
// what they mean. IcomNetworkLink implements it over Wi-Fi. A Bluetooth or USB
// link would implement the same protocol and nothing above this layer would change.
//
// Channels
//   CI-V   control bytes, both directions
//   Audio  received audio as mono samples (transmit audio will be added here later)

import Foundation

/// A block of received audio: mono samples in -1...1.
struct LinkAudio: Sendable {
    let samples: [Float]
    let sampleRate: Double
}

enum LinkState: Equatable, Sendable {
    case idle
    case connecting(step: String)                       // human-readable progress
    case connected(radioName: String, civAddress: UInt8)
    case failed(reason: String)
}

protocol RadioLink: AnyObject {
    /// Called whenever the link state changes. May be called on any thread.
    var onStateChange: (@Sendable (LinkState) -> Void)? { get set }

    /// Raw CI-V bytes from the radio. A chunk may hold part of a frame or several
    /// frames, so the receiver must reassemble them. May be called on any thread.
    var onCIVData: (@Sendable ([UInt8]) -> Void)? { get set }

    /// Received audio. May be called on any thread, typically every 20 ms.
    var onAudio: (@Sendable (LinkAudio) -> Void)? { get set }

    func connect()
    func disconnect()

    /// Sends one complete CI-V frame (FE FE <to> <from> ... FD). Safe from any thread.
    func sendCIV(_ frame: [UInt8])
}
