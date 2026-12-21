import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

/// Owns the on-device model: download, load, streaming translation, and the
/// model-switch flow. Translation runs ONLY through the downloaded model
/// files via MLX. This app contains no calls to any system translation
/// service or network translation API.
@MainActor
final class TranslatorEngine: ObservableObject {
    enum LoadState: Equatable {
        case needsDownload
        case downloading(Double)
        case loading
        case ready
        case failed(String)
    }

    @Published var loadState: LoadState
    @Published var activeModel: ModelOption
    @Published var isTranslating = false

    private var container: ModelContainer?
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let activeModel = "activeModelID"
        static func ready(_ id: String) -> String { "modelReady.\(id)" }
    }

    init() {
        let resolved: ModelOption
        if let saved = UserDefaults.standard.string(forKey: Keys.activeModel),
           let option = ModelOption(rawValue: saved) {
            resolved = option
        } else {
            resolved = .light4bit
        }
        activeModel = resolved
        if UserDefaults.standard.bool(forKey: Keys.ready(resolved.rawValue)) {
            loadState = .loading
        } else {
            loadState = .needsDownload
        }
    }

    var modelIsReady: Bool {
        defaults.bool(forKey: Keys.ready(activeModel.rawValue))
    }

    /// Called from the download screen before the first download.
    func chooseModelForDownload(_ option: ModelOption) {
        activeModel = option
        defaults.set(option.rawValue, forKey: Keys.activeModel)
    }

    func startLoadIfNeeded() async {
        if modelIsReady { await loadModel() }
    }

    func loadModel() async {
        if case .ready = loadState { return }
        if case .downloading = loadState { return }
        let option = activeModel
        loadState = .downloading(0)
        do {
            let loaded = try await LLMModelFactory.shared.loadContainer(
                from: #hubDownloader(),
                using: #huggingFaceTokenizerLoader(),
                configuration: ModelConfiguration(id: option.repoID),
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
            defaults.set(true, forKey: Keys.ready(option.rawValue))
            loadState = .ready
        } catch {
            loadState = .failed(error.localizedDescription)
        }
    }

    /// Streaming translation: `onChunk` receives the full text generated so
    /// far after every token; `onStats` receives a live statistics line.
    /// Returns the final trimmed translation, or nil on failure.
    func translateStream(
        _ text: String,
        from source: Language,
        to target: Language,
        style: ToneStyle,
        onChunk: @escaping (String) -> Void,
        onStats: @escaping (String) -> Void
    ) async -> String? {
        guard let container else { return nil }
        isTranslating = true
        defer { isTranslating = false }

        let sourcePhrase = source == .auto
            ? "the source language (detect it automatically)"
            : source.promptName
        let instructions = """
            You are a professional translator. Translate the user's text from \
            \(sourcePhrase) to \(target.promptName). \
            \(style.instruction) \
            Output ONLY the translation itself: no explanations, no notes, \
            no original text, no quotation marks around the result. \
            Preserve line breaks.
            """
        let session = ChatSession(container, instructions: instructions)
        let start = Date()
        var output = ""
        do {
            for try await detail in session.streamDetails(to: text) {
                if case .chunk(let chunk) = detail {
                    output += chunk
                    onChunk(output)
                    let elapsed = max(Date().timeIntervalSince(start), 0.1)
                    let rate = Double(output.count) / elapsed
                    onStats(
                        "已生成 \(output.count) 字 · \(String(format: "%.0f", rate)) 字/秒 · \(String(format: "%.1f", elapsed)) 秒")
                }
            }
            let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        } catch {
            return nil
        }
    }

    // MARK: - Model switching

    /// Deletes the given model's downloaded files from the hub cache.
    func deleteModelFiles(_ option: ModelOption) {
        let fm = FileManager.default
        for root in Self.hubCacheRoots() {
            let folder = root.appendingPathComponent(option.cacheFolderName)
            try? fm.removeItem(at: folder)
        }
        defaults.set(false, forKey: Keys.ready(option.rawValue))
    }

    /// Total size of the downloaded files for a model (0 when absent).
    func downloadedSize(_ option: ModelOption) -> Int64 {
        let fm = FileManager.default
        for root in Self.hubCacheRoots() {
            let folder = root.appendingPathComponent(option.cacheFolderName)
            if fm.fileExists(atPath: folder.path) {
                return Self.directorySize(folder)
            }
        }
        return 0
    }

    /// The model-switch flow: delete the current model's files, remember the
    /// new choice, then terminate the app. On the next launch the app starts
    /// at the download screen for the new model. Only one model is ever kept
    /// on disk at a time.
    func performModelSwitch(to newOption: ModelOption) -> Never {
        deleteModelFiles(activeModel)
        defaults.set(newOption.rawValue, forKey: Keys.activeModel)
        defaults.synchronize()
        exit(0)
    }

    static func hubCacheRoots() -> [URL] {
        let fm = FileManager.default
        var roots: [URL] = []
        let home = URL(fileURLWithPath: NSHomeDirectory())
        roots.append(home.appendingPathComponent(".cache/huggingface/hub"))
        if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            roots.append(caches.appendingPathComponent("huggingface/hub"))
            roots.append(caches.appendingPathComponent(".cache/huggingface/hub"))
        }
        if let support = fm.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first {
            roots.append(support.appendingPathComponent("huggingface/hub"))
        }
        return roots
    }

    static func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }
}
