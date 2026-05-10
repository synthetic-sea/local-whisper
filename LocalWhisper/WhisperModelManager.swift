import Foundation

struct WhisperModel: Equatable {
    let id: String
    let displayName: String
    let fileName: String
}

final class WhisperModelManager {
    static let availableModels = [
        WhisperModel(
            id: "large-v3-turbo",
            displayName: "Large v3 Turbo",
            fileName: "ggml-large-v3-turbo.bin"
        ),
        WhisperModel(
            id: "large-v3",
            displayName: "Large v3",
            fileName: "ggml-large-v3.bin"
        )
    ]

    private let selectedModelIDKey = "selectedWhisperModelID"

    var selectedModel: WhisperModel {
        let selectedID = UserDefaults.standard.string(forKey: selectedModelIDKey)
        return Self.availableModels.first { $0.id == selectedID } ?? Self.availableModels[0]
    }

    func selectModel(id: String) {
        guard Self.availableModels.contains(where: { $0.id == id }) else { return }
        UserDefaults.standard.set(id, forKey: selectedModelIDKey)
    }

    func modelURL(for model: WhisperModel) -> URL {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return appSupport
            .appendingPathComponent("LocalWhisper/models/\(model.fileName)")
    }

    func modelExists(_ model: WhisperModel) -> Bool {
        FileManager.default.fileExists(atPath: modelURL(for: model).path)
    }
}
