import AppKit
import AVFoundation
import UserNotifications

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private enum DictationState {
        case idle
        case recording
        case processing
    }

    private var statusBar: StatusBarController!
    private var hotkey: HotkeyMonitor!
    private var recorder: AudioRecorder!
    private var transcriber: WhisperTranscriber!
    private var inputDeviceManager: AudioInputDeviceManager!
    private var modelManager: WhisperModelManager!
    private var dictationState: DictationState = .idle
    private var pendingStop: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        requestPermissions()

        inputDeviceManager = AudioInputDeviceManager()
        modelManager = WhisperModelManager()
        statusBar = StatusBarController(
            inputDeviceManager: inputDeviceManager,
            modelManager: modelManager,
            onModelSelected: { [weak self] modelID in
                self?.selectModel(id: modelID)
            }
        )
        recorder = AudioRecorder(inputDeviceManager: inputDeviceManager)
        transcriber = WhisperTranscriber(modelManager: modelManager)

        hotkey = HotkeyMonitor(
            onKeyDown: { [weak self] in self?.startRecording() },
            onKeyUp:   { [weak self] in self?.stopAndTranscribe() }
        )
    }

    private func startRecording() {
        if let pendingStop {
            pendingStop.cancel()
            self.pendingStop = nil
            dictationState = .recording
            statusBar.setStatus(.recording)
            return
        }

        guard dictationState == .idle else { return }

        dictationState = .recording
        statusBar.setStatus(.recording)
        recorder.start()
    }

    private func stopAndTranscribe() {
        guard dictationState == .recording, pendingStop == nil else { return }

        let stopWork = DispatchWorkItem { [weak self] in
            self?.finishRecordingAndTranscribe()
        }
        pendingStop = stopWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: stopWork)
    }

    private func finishRecordingAndTranscribe() {
        guard dictationState == .recording else { return }

        pendingStop = nil
        dictationState = .processing
        statusBar.setStatus(.processing)

        recorder.stop { [weak self] audioURL in
            guard let self, let audioURL else {
                self?.dictationState = .idle
                self?.statusBar.setStatus(.idle)
                return
            }
            Task {
                do {
                    let text = try await self.transcriber.transcribe(audioURL: audioURL)
                    await MainActor.run {
                        self.pasteText(text)
                        self.dictationState = .idle
                        self.statusBar.setStatus(.idle)
                    }
                } catch {
                    print("Transcription error: \(error)")
                    await MainActor.run {
                        self.dictationState = .idle
                        self.statusBar.setStatus(.idle)
                    }
                }
            }
        }
    }

    private func pasteText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed + " ", forType: .string)

        let source = CGEventSource(stateID: .hidSystemState)
        let vKey: CGKeyCode = 0x09
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let keyUp   = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        keyDown?.flags = .maskCommand
        keyUp?.flags   = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }

    private func selectModel(id: String) {
        modelManager.selectModel(id: id)
        transcriber.reloadSelectedModel()
    }

    private func requestPermissions() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted { print("Microphone permission denied") }
        }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let trusted = AXIsProcessTrustedWithOptions(options as CFDictionary)
        if !trusted {
            print("Accessibility permission needed - grant it in System Settings and relaunch")
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
