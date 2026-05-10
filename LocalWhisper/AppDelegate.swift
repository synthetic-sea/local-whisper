import AppKit
import AVFoundation
import UserNotifications

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var statusBar: StatusBarController!
    private var hotkey: HotkeyMonitor!
    private var recorder: AudioRecorder!
    private var transcriber: WhisperTranscriber!
    private var inputDeviceManager: AudioInputDeviceManager!
    private var modelManager: WhisperModelManager!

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
        statusBar.setRecording(true)
        recorder.start()
    }

    private func stopAndTranscribe() {
        recorder.stop { [weak self] audioURL in
            guard let self, let audioURL else { return }
            Task {
                do {
                    let text = try await self.transcriber.transcribe(audioURL: audioURL)
                    await MainActor.run {
                        self.statusBar.setRecording(false)
                        self.pasteText(text)
                    }
                } catch {
                    print("Transcription error: \(error)")
                    await MainActor.run { self.statusBar.setRecording(false) }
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
