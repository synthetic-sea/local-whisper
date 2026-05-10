import Foundation
import AudioToolbox

class AudioRecorder {
    private let inputDeviceManager: AudioInputDeviceManager
    private var queue: AudioQueueRef?
    private var audioFile: AudioFileID?
    private var currentPacket: Int64 = 0
    private var isRecording = false

    private let bufferCount = 3
    private let bufferByteSize: UInt32 = 32_000

    init(inputDeviceManager: AudioInputDeviceManager) {
        self.inputDeviceManager = inputDeviceManager
    }

    private var outputURL: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("localwhisper_recording.caf")
    }

    func start() {
        do {
            if isRecording {
                stop { _ in }
            }

            try? FileManager.default.removeItem(at: outputURL)

            var format = recordingFormat
            var queue: AudioQueueRef?
            var status = AudioQueueNewInput(
                &format,
                audioQueueInputCallback,
                Unmanaged.passUnretained(self).toOpaque(),
                nil,
                nil,
                0,
                &queue
            )
            try check(status, "AudioQueueNewInput failed")

            guard let queue else {
                throw RecorderError.queueCreationFailed
            }

            if let device = inputDeviceManager.selectedDevice() {
                do {
                    try setCurrentDevice(uid: device.uid, on: queue)
                } catch {
                    print("Failed to select \(device.name), falling back to system default input: \(error)")
                }
            }

            var audioFile: AudioFileID?
            status = AudioFileCreateWithURL(
                outputURL as CFURL,
                kAudioFileCAFType,
                &format,
                AudioFileFlags.eraseFile,
                &audioFile
            )
            try check(status, "AudioFileCreateWithURL failed")

            guard let audioFile else {
                throw RecorderError.audioFileCreationFailed
            }

            for _ in 0..<bufferCount {
                var buffer: AudioQueueBufferRef?
                status = AudioQueueAllocateBuffer(queue, bufferByteSize, &buffer)
                try check(status, "AudioQueueAllocateBuffer failed")

                if let buffer {
                    status = AudioQueueEnqueueBuffer(queue, buffer, 0, nil)
                    try check(status, "AudioQueueEnqueueBuffer failed")
                }
            }

            self.queue = queue
            self.audioFile = audioFile
            currentPacket = 0
            isRecording = true

            status = AudioQueueStart(queue, nil)
            try check(status, "AudioQueueStart failed")
        } catch {
            print("Failed to start recording: \(error)")
            cleanup()
        }
    }

    func stop(completion: @escaping (URL?) -> Void) {
        guard isRecording, let queue else {
            completion(nil)
            return
        }

        isRecording = false
        AudioQueueStop(queue, true)
        cleanup()
        completion(outputURL)
    }

    fileprivate func handleInputBuffer(
        queue: AudioQueueRef,
        buffer: AudioQueueBufferRef,
        packetCount: UInt32,
        packetDescriptions: UnsafePointer<AudioStreamPacketDescription>?
    ) {
        guard isRecording, let audioFile else { return }

        var packetsToWrite = packetCount
        if packetsToWrite == 0 {
            packetsToWrite = buffer.pointee.mAudioDataByteSize / recordingFormat.mBytesPerPacket
        }

        if packetsToWrite > 0 {
            let status = AudioFileWritePackets(
                audioFile,
                false,
                buffer.pointee.mAudioDataByteSize,
                packetDescriptions,
                currentPacket,
                &packetsToWrite,
                buffer.pointee.mAudioData
            )

            if status == noErr {
                currentPacket += Int64(packetsToWrite)
            } else {
                print("AudioFileWritePackets failed: \(status)")
            }
        }

        if isRecording {
            let status = AudioQueueEnqueueBuffer(queue, buffer, 0, nil)
            if status != noErr {
                print("AudioQueueEnqueueBuffer failed: \(status)")
            }
        }
    }

    private var recordingFormat: AudioStreamBasicDescription {
        AudioStreamBasicDescription(
            mSampleRate: 16_000,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2,
            mFramesPerPacket: 1,
            mBytesPerFrame: 2,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 16,
            mReserved: 0
        )
    }

    private func cleanup() {
        if let queue {
            AudioQueueDispose(queue, true)
            self.queue = nil
        }

        if let audioFile {
            AudioFileClose(audioFile)
            self.audioFile = nil
        }

        isRecording = false
    }

    private func setCurrentDevice(uid: String, on queue: AudioQueueRef) throws {
        var deviceUID = uid as CFString
        let status = withUnsafePointer(to: &deviceUID) { pointer in
            AudioQueueSetProperty(
                queue,
                kAudioQueueProperty_CurrentDevice,
                pointer,
                UInt32(MemoryLayout<CFString>.size)
            )
        }
        try check(status, "Could not select audio input device")
    }

    private func check(_ status: OSStatus, _ message: String) throws {
        guard status == noErr else {
            throw NSError(
                domain: NSOSStatusErrorDomain,
                code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }
    }

    enum RecorderError: LocalizedError {
        case queueCreationFailed
        case audioFileCreationFailed

        var errorDescription: String? {
            switch self {
            case .queueCreationFailed: return "Audio queue was not created"
            case .audioFileCreationFailed: return "Audio file was not created"
            }
        }
    }
}

private let audioQueueInputCallback: AudioQueueInputCallback = { userData, queue, buffer, _, packets, descriptions in
    guard let userData else { return }
    let recorder = Unmanaged<AudioRecorder>.fromOpaque(userData).takeUnretainedValue()
    recorder.handleInputBuffer(
        queue: queue,
        buffer: buffer,
        packetCount: packets,
        packetDescriptions: descriptions
    )
}
