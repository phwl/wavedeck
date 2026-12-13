// GUI LAYER
//
// Captures the microphone while transmitting and delivers mono blocks at the
// radio's transmit sample rate (8 kHz) on the main thread.
// Needs microphone permission (asked the first time); see README for the settings.

import AVFoundation

@MainActor
final class MicrophoneCapture {

    /// Mono samples in -1...1 at the requested sample rate, on the main thread.
    var onAudio: ((AudioBlock) -> Void)?
    /// Called with a message if the microphone cannot be used.
    var onError: ((String) -> Void)?

    /// Applied to the microphone before the limiter. Takes effect at once, also mid-transmission.
    var micGain: Float {
        get { gain.value }
        set { gain.value = newValue }
    }
    private let gain = SharedGain(1.0)

    private let engine = AVAudioEngine()
    private(set) var isRunning = false
    private var sampleRate: Double = 8000
    private var configObserver: NSObjectProtocol?
    private var lastBlock = Date()
    private var watchdog: Task<Void, Never>?

    /// Asks for microphone permission if needed. Calls back on the main thread.
    func requestPermission(_ completion: @escaping @MainActor (Bool) -> Void) {
        #if os(iOS)
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(granted) } }
        }
        #else
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(granted) } }
        }
        #endif
    }

    func start(sampleRate: Double) {
        guard !isRunning else { return }
        self.sampleRate = sampleRate
        // The system can reconfigure audio (another app, a headset, a route change), which
        // silently stops the engine. Restart the microphone when that happens.
        if configObserver == nil {
            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restartAfterConfigurationChange() }
            }
        }
        #if os(iOS)
        AudioSessionSetup.activate()
        #endif
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0,
              let converter = MonoConverter(from: inputFormat, toSampleRate: sampleRate) else {
            onError?("Microphone not available")
            return
        }
        let gain = self.gain
        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            let samples = converter.convert(buffer, gain: gain.value)
            guard !samples.isEmpty else { return }
            let block = AudioBlock(samples: samples, sampleRate: sampleRate)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.lastBlock = Date()
                    self?.onAudio?(block)
                }
            }
        }
        do {
            try engine.start()
            isRunning = true
            lastBlock = Date()
            startWatchdog()
        } catch {
            input.removeTap(onBus: 0)
            onError?("Microphone could not start: \(error.localizedDescription)")
        }
    }

    func stop() {
        watchdog?.cancel()
        watchdog = nil
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }

    private func restartAfterConfigurationChange() {
        guard isRunning else { return }
        print("[MIC] audio configuration changed, restarting the microphone")
        stop()
        start(sampleRate: sampleRate)
    }

    /// Notices if microphone audio stops arriving while it should be running.
    private func startWatchdog() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self, self.isRunning, !Task.isCancelled else { return }
                if Date().timeIntervalSince(self.lastBlock) > 1 {
                    print("[MIC] no microphone audio for 1 s (engine running: \(self.engine.isRunning)), restarting")
                    self.stop()
                    self.start(sampleRate: self.sampleRate)
                    return
                }
            }
        }
    }
}

/// Converts microphone buffers to mono Float samples at a target rate. Used on the audio thread.
private final class MonoConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat
    // Limiter: peaks above `limit` are turned down smoothly instead of being clipped.
    private let limit: Float = 0.7              // about -3 dBFS
    private let release: Float                  // envelope decay per sample
    private var envelope: Float = 0

    init?(from input: AVAudioFormat, toSampleRate rate: Double) {
        guard let output = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let converter = AVAudioConverter(from: input, to: output) else { return nil }
        self.converter = converter
        self.outputFormat = output
        self.release = Float(exp(-1.0 / (0.15 * rate)))     // recovers over about 150 ms
    }

    func convert(_ buffer: AVAudioPCMBuffer, gain: Float) -> [Float] {
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return [] }

        let supplied = SuppliedFlag()
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if supplied.value {
                status.pointee = .noDataNow
                return nil
            }
            supplied.value = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = output.floatChannelData?[0] else { return [] }
        let n = Int(output.frameLength)
        var samples = [Float](repeating: 0, count: n)
        for i in 0..<n {
            var y = channel[i] * gain
            let a = abs(y)
            envelope = a > envelope ? a : envelope * release     // instant attack, slow release
            if envelope > limit { y *= limit / envelope }
            samples[i] = max(-1, min(1, y))
        }
        return samples
    }
}

/// A gain value shared between the main thread and the audio thread.
final class SharedGain: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Float
    init(_ value: Float) { stored = value }
    var value: Float {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

private final class SuppliedFlag: @unchecked Sendable {
    var value = false
}
