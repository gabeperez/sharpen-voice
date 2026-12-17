@preconcurrency import AVFoundation
import Foundation

enum AudioRecorderError: LocalizedError {
    case permissionDenied
    case converterUnavailable
    case emptyRecording

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Microphone access is denied. Enable it in System Settings > Privacy & Security > Microphone."
        case .converterUnavailable:
            "Could not initialize audio format converter."
        case .emptyRecording:
            "No speech was detected. Try speaking a bit louder or longer."
        }
    }
}

final class AudioRecorder: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let bufferLock = NSLock()
    private var pcmData = Data()
    private var isRecording = false

    var onLevelUpdate: (@Sendable (Float) -> Void)?

    func requestPermissionIfNeeded() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    func startRecording() throws {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw AudioRecorderError.permissionDenied
        }

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        ) else {
            throw AudioRecorderError.converterUnavailable
        }

        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw AudioRecorderError.converterUnavailable
        }

        bufferLock.lock()
        pcmData = Data()
        pcmData.reserveCapacity(16_000 * 2 * 10)
        isRecording = true
        bufferLock.unlock()

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }

            let ratio = targetFormat.sampleRate / inputFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
            guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

            var error: NSError?
            var consumed = false
            converter.convert(to: converted, error: &error) { _, outStatus in
                if consumed {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                consumed = true
                outStatus.pointee = .haveData
                return buffer
            }

            if error == nil, converted.frameLength > 0, let channelData = converted.int16ChannelData {
                let sampleCount = Int(converted.frameLength)
                let byteCount = sampleCount * MemoryLayout<Int16>.size
                let chunk = Data(bytes: channelData[0], count: byteCount)

                var sumSquares: Double = 0
                let samples = channelData[0]
                for idx in 0..<sampleCount {
                    let normalized = Double(samples[idx]) / Double(Int16.max)
                    sumSquares += normalized * normalized
                }
                let rms = Float(sqrt(sumSquares / Double(max(sampleCount, 1))))
                let scaledLevel = min(1.0, pow(rms * 8.0, 0.75))

                self.bufferLock.lock()
                if self.isRecording {
                    self.pcmData.append(chunk)
                }
                self.bufferLock.unlock()

                self.onLevelUpdate?(scaledLevel)
            }
        }

        engine.prepare()
        try engine.start()
    }

    func stopRecording() throws -> Data {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()

        bufferLock.lock()
        isRecording = false
        let captured = pcmData
        pcmData = Data()
        bufferLock.unlock()

        let trimmed = trimSilence(from: captured)

        // Require at least ~0.2s of speech (6400 bytes at 16kHz 16-bit mono)
        guard trimmed.count >= 6_400 else {
            throw AudioRecorderError.emptyRecording
        }

        return WAVEncoder.wrapPCM16Mono(pcmData: trimmed, sampleRate: 16_000)
    }

    func cancelRecording() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()

        bufferLock.lock()
        isRecording = false
        pcmData = Data()
        bufferLock.unlock()
    }

    /// Trims dead air at the start and end of a 16kHz 16-bit mono PCM buffer while preserving 120ms padding.
    private func trimSilence(from data: Data) -> Data {
        let sampleCount = data.count / 2
        guard sampleCount > 3_200 else { return data }

        let windowSamples = 320 // 20ms
        let threshold: Int32 = 380 // ~-38 dBFS
        let paddingSamples = 1_920 // 120ms

        var firstActive = 0
        var lastActive = sampleCount - 1
        var foundVoice = false

        data.withUnsafeBytes { raw in
            guard let samples = raw.bindMemory(to: Int16.self).baseAddress else { return }

            var idx = 0
            while idx + windowSamples <= sampleCount {
                var peak: Int32 = 0
                for j in 0..<windowSamples {
                    let v = abs(Int32(samples[idx + j]))
                    if v > peak { peak = v }
                }
                if peak >= threshold {
                    firstActive = max(0, idx - paddingSamples)
                    foundVoice = true
                    break
                }
                idx += windowSamples
            }

            if foundVoice {
                var back = sampleCount - windowSamples
                while back >= firstActive {
                    var peak: Int32 = 0
                    for j in 0..<windowSamples {
                        let v = abs(Int32(samples[back + j]))
                        if v > peak { peak = v }
                    }
                    if peak >= threshold {
                        lastActive = min(sampleCount - 1, back + windowSamples + paddingSamples)
                        break
                    }
                    back -= windowSamples
                }
            }
        }

        guard foundVoice, lastActive > firstActive else { return data }
        let startByte = firstActive * 2
        let endByte = min(data.count, (lastActive + 1) * 2)
        return data.subdata(in: startByte..<endByte)
    }
}
