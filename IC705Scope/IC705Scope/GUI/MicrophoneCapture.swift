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

    var micGain: Float = 1.0

    private let engine = AVAudioEngine()
    private(set) var isRunning = false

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
        let gain = micGain
        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            let samples = converter.convert(buffer, gain: gain)
            guard !samples.isEmpty else { return }
            let block = AudioBlock(samples: samples, sampleRate: sampleRate)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.onAudio?(block) }
            }
        }
        do {
            try engine.start()
            isRunning = true
        } catch {
            input.removeTap(onBus: 0)
            onError?("Microphone could not start: \(error.localizedDescription)")
        }
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }
}

/// Converts microphone buffers to mono Float samples at a target rate. Used on the audio thread.
private final class MonoConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat

    init?(from input: AVAudioFormat, toSampleRate rate: Double) {
        guard let output = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let converter = AVAudioConverter(from: input, to: output) else { return nil }
        self.converter = converter
        self.outputFormat = output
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
        return (0..<Int(output.frameLength)).map { max(-1, min(1, channel[$0] * gain)) }
    }
}

private final class SuppliedFlag: @unchecked Sendable {
    var value = false
}
