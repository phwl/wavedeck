// GUI LAYER
//
// Plays received audio through the device's speaker or headphones.
// A short buffer (startThreshold) smooths out Wi-Fi jitter; if audio piles up
// beyond maxQueued (e.g. after a stall) new blocks are dropped to stay close to live.

import AVFoundation

@MainActor
final class AudioPlayer {

    var volume: Float = 0.8 {
        didSet { player.volume = volume }
    }

    var isMuted = false {
        didSet { if isMuted { stop() } }
    }

    private let startThreshold = 0.15      // seconds buffered before playback starts
    private let maxQueued = 0.5            // seconds; beyond this, drop audio to catch up

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    private let queued = QueuedSeconds()

    init() {
        engine.attach(player)
    }

    /// Schedules one block for playback.
    func play(_ block: AudioBlock) {
        guard !isMuted, !block.samples.isEmpty, block.sampleRate > 0 else { return }
        if format?.sampleRate != block.sampleRate {
            guard configure(sampleRate: block.sampleRate) else { return }
        }
        guard let format, queued.seconds < maxQueued,
              let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(block.samples.count)),
              let channel = buffer.floatChannelData?[0] else { return }

        buffer.frameLength = buffer.frameCapacity
        block.samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: block.samples.count) }
        }

        let duration = Double(block.samples.count) / block.sampleRate
        let queued = self.queued
        queued.add(duration)
        player.scheduleBuffer(buffer) { queued.add(-duration) }

        if !player.isPlaying && queued.seconds >= startThreshold {
            player.play()
        }
    }

    func stop() {
        player.stop()
        engine.stop()
        queued.reset()
        format = nil
    }

    /// Connects the player for `sampleRate`; the mixer converts to the output rate.
    private func configure(sampleRate: Double) -> Bool {
        stop()
        guard let newFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return false }
        engine.disconnectNodeOutput(player)
        engine.connect(player, to: engine.mainMixerNode, format: newFormat)
        #if os(iOS)
        AudioSessionSetup.activate()
        #endif
        do {
            try engine.start()
        } catch {
            print("[Audio] could not start: \(error.localizedDescription)")
            return false
        }
        player.volume = volume
        format = newFormat
        return true
    }
}

/// Seconds of audio scheduled but not yet played. Updated from the audio thread.
private final class QueuedSeconds: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0.0

    var seconds: Double {
        lock.lock(); defer { lock.unlock() }
        return value
    }

    func add(_ delta: Double) {
        lock.lock(); value = max(0, value + delta); lock.unlock()
    }

    func reset() {
        lock.lock(); value = 0; lock.unlock()
    }
}

#if os(iOS)
/// One audio session for both playback and the microphone, so starting to transmit
/// does not interrupt receive audio.
enum AudioSessionSetup {
    static func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default,
                                 options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowBluetooth])
        try? session.setActive(true)
    }
}
#endif
