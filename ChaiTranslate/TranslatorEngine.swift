import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

enum Language: String, CaseIterable, Identifiable {
    case zhTW = "繁體中文"
    case en = "English"
    case ja = "日本語"

    var id: String { rawValue }

    /// Name used inside the English instruction prompt for the model.
    var promptName: String {
        switch self {
        case .zhTW: return "Traditional Chinese (Taiwan usage)"
        case .en: return "English"
        case .ja: return "Japanese"
        }
    }
}

@MainActor
final class TranslatorEngine: ObservableObject {
    enum LoadState: Equatable {
        case notLoaded
        case downloading(Double)
        case ready
        case failed(String)
    }

    @Published var loadState: LoadState = .notLoaded
    @Published var isTranslating = false

    private var container: ModelContainer?

    private let configuration = ModelConfiguration(
        id: "mlx-community/Qwen3-4B-Instruct-2507-4bit")

    func loadModel() async {
        if case .ready = loadState { return }
        if case .downloading = loadState { return }
        loadState = .downloading(0)
        do {
            let loaded = try await LLMModelFactory.shared.loadContainer(
                from: #hubDownloader(),
                using: #huggingFaceTokenizerLoader(),
                configuration: configuration,
                progressHandler: { [weak self] progress in
                    let fraction = progress.fractionCompleted
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if case .downloading = self.loadState {
                            self.loadState = .downloading(fraction)
                        }
                    }
                })
            container = loaded
            loadState = .ready
        } catch {
            loadState = .failed(error.localizedDescription)
        }
    }

    /// Returns the translated text, or nil on failure (see `translateError`).
    func translate(_ text: String, from source: Language, to target: Language) async -> String? {
        guard let container else {
            translateError = "模型尚未載入完成。"
            return nil
        }
        isTranslating = true
        translateError = nil
        defer { isTranslating = false }

        let instructions = """
            You are a professional translator. Translate the user's text from \
            \(source.promptName) to \(target.promptName). \
            Output ONLY the translation itself: no explanations, no notes, \
            no original text, no quotation marks around the result. \
            Keep the tone natural and idiomatic, and preserve line breaks.
            """
        let session = ChatSession(
            container,
            instructions: instructions)
        do {
            let result = try await session.respond(to: text)
            return result.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            translateError = error.localizedDescription
            return nil
        }
    }

    @Published var translateError: String?
}
