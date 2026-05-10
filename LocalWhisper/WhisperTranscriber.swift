import Foundation
import AVFoundation
import UserNotifications
import whisper

class WhisperTranscriber {
    private let modelManager: WhisperModelManager
    private var ctx: OpaquePointer?

    private var modelURL: URL {
        modelManager.modelURL(for: modelManager.selectedModel)
    }

    init(modelManager: WhisperModelManager) {
        self.modelManager = modelManager
        loadModel()
    }

    func reloadSelectedModel() {
        if let ctx {
            whisper_free(ctx)
            self.ctx = nil
        }
        loadModel()
    }

    private func loadModel() {
        let path = modelURL.path
        guard FileManager.default.fileExists(atPath: path) else {
            print("Model not found at \(path)")
            postMissingModelNotification()
            return
        }
        var contextParams = whisper_context_default_params()
        contextParams.use_gpu = true
        contextParams.flash_attn = false

        ctx = whisper_init_from_file_with_params(path, contextParams)
        if ctx == nil {
            print("whisper_init_from_file failed")
        }
    }

    private func postMissingModelNotification() {
        let content = UNMutableNotificationContent()
        content.title = "LocalWhisper"
        content.body = "LocalWhisper: model file not found. See README for download instructions."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "localwhisper.model-missing",
            content: content,
            trigger: nil
        )

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                print("Notification permission error: \(error)")
                return
            }
            guard granted else {
                print("Notification permission denied")
                return
            }
            center.add(request) { error in
                if let error {
                    print("Missing model notification error: \(error)")
                } else {
                    print("Missing model notification scheduled")
                }
            }
        }
    }

    func transcribe(audioURL: URL) async throws -> String {
        guard let ctx else { throw TranscriberError.modelNotLoaded }

        let samples = try loadSamples(from: audioURL)

        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.print_realtime   = false
        params.print_progress   = false
        params.print_timestamps = false
        params.single_segment   = false

        let lang = "en" as NSString
        params.language = lang.utf8String

        let result = samples.withUnsafeBufferPointer { ptr in
            whisper_full(ctx, params, ptr.baseAddress, Int32(ptr.count))
        }

        guard result == 0 else { throw TranscriberError.transcriptionFailed }

        var text = ""
        let nSegments = whisper_full_n_segments(ctx)
        for i in 0..<nSegments {
            if let segment = whisper_full_get_segment_text(ctx, i) {
                text += String(cString: segment)
            }
        }

        return text
    }

    private func loadSamples(from url: URL) throws -> [Float] {
        let audioFile = try AVAudioFile(forReading: url)

        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        ) else { throw TranscriberError.audioFormatError }

        guard let converter = AVAudioConverter(
            from: audioFile.processingFormat,
            to: targetFormat
        ) else { throw TranscriberError.audioFormatError }

        let frameCount = AVAudioFrameCount(audioFile.length)

        guard let inputBuffer = AVAudioPCMBuffer(
            pcmFormat: audioFile.processingFormat,
            frameCapacity: frameCount
        ) else { throw TranscriberError.audioFormatError }

        try audioFile.read(into: inputBuffer)

        let sampleRateRatio = targetFormat.sampleRate / audioFile.processingFormat.sampleRate
        let outputFrameCapacity = AVAudioFrameCount(ceil(Double(frameCount) * sampleRateRatio)) + 1024

        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: targetFormat,
            frameCapacity: outputFrameCapacity
        ) else { throw TranscriberError.audioFormatError }

        var didProvideInput = false
        var conversionError: NSError?
        converter.convert(to: outputBuffer, error: &conversionError) { _, outStatus in
            if didProvideInput {
                outStatus.pointee = .endOfStream
                return nil
            }

            didProvideInput = true
            outStatus.pointee = .haveData
            return inputBuffer
        }

        if let error = conversionError { throw error }

        let floatData = outputBuffer.floatChannelData![0]
        return Array(UnsafeBufferPointer(start: floatData, count: Int(outputBuffer.frameLength)))
    }

    enum TranscriberError: LocalizedError {
        case modelNotLoaded
        case transcriptionFailed
        case audioFormatError

        var errorDescription: String? {
            switch self {
            case .modelNotLoaded:      return "Whisper model not loaded"
            case .transcriptionFailed: return "whisper_full() returned non-zero"
            case .audioFormatError:    return "Audio format conversion failed"
            }
        }
    }

    deinit {
        if let ctx { whisper_free(ctx) }
    }
}
