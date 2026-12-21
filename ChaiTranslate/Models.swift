import Foundation

enum Language: String, CaseIterable, Identifiable, Codable {
    case auto = "自動偵測"
    case zhTW = "繁體中文"
    case en = "English"
    case ja = "日本語"
    case ko = "한국어"
    case vi = "Tiếng Việt"
    case th = "ไทย"
    case id = "Bahasa Indonesia"
    case fr = "Français"
    case de = "Deutsch"
    case es = "Español"

    var id: String { rawValue }

    static var targetLanguages: [Language] { allCases.filter { $0 != .auto } }

    /// Name used inside the English instruction prompt for the model.
    var promptName: String {
        switch self {
        case .auto: return ""
        case .zhTW: return "Traditional Chinese (Taiwan usage)"
        case .en: return "English"
        case .ja: return "Japanese"
        case .ko: return "Korean"
        case .vi: return "Vietnamese"
        case .th: return "Thai"
        case .id: return "Indonesian"
        case .fr: return "French"
        case .de: return "German"
        case .es: return "Spanish"
        }
    }

    /// BCP-47 locale for speech synthesis / recognition.
    var localeID: String {
        switch self {
        case .auto, .zhTW: return "zh-TW"
        case .en: return "en-US"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        case .vi: return "vi-VN"
        case .th: return "th-TH"
        case .id: return "id-ID"
        case .fr: return "fr-FR"
        case .de: return "de-DE"
        case .es: return "es-ES"
        }
    }

    /// Language code for the Vision text recognizer.
    var visionLanguage: String {
        switch self {
        case .auto, .zhTW: return "zh-Hant"
        case .en: return "en-US"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        case .vi: return "vi-VN"
        case .th: return "th-TH"
        case .id: return "id-ID"
        case .fr: return "fr-FR"
        case .de: return "de-DE"
        case .es: return "es-ES"
        }
    }
}

enum ToneStyle: String, CaseIterable, Identifiable, Codable {
    case casual = "口語"
    case standard = "標準"
    case formal = "正式禮貌"

    var id: String { rawValue }

    var instruction: String {
        switch self {
        case .casual:
            return "Use a natural, casual, conversational tone, the way friends talk."
        case .standard:
            return "Use a natural, neutral tone suitable for everyday communication."
        case .formal:
            return "Use a formal, polite and respectful tone, including appropriate honorifics (for example keigo in Japanese)."
        }
    }
}

enum ModelOption: String, CaseIterable, Identifiable {
    case quality8bit
    case light4bit

    var id: String { rawValue }

    var repoID: String {
        switch self {
        case .quality8bit: return "lmstudio-community/Qwen3-4B-Instruct-2507-MLX-8bit"
        case .light4bit: return "mlx-community/Qwen3-4B-Instruct-2507-4bit"
        }
    }

    var displayName: String {
        switch self {
        case .quality8bit: return "高品質（8-bit）"
        case .light4bit: return "輕量（4-bit）"
        }
    }

    var sizeDescription: String {
        switch self {
        case .quality8bit: return "約 4.3 GB"
        case .light4bit: return "約 2.3 GB"
        }
    }

    var detail: String {
        switch self {
        case .quality8bit: return "Qwen3-4B-Instruct-2507 · 8-bit 量化，幾乎無損，譯文最準確"
        case .light4bit: return "Qwen3-4B-Instruct-2507 · 4-bit 量化，下載快、省空間"
        }
    }

    /// Folder name used by the Hugging Face hub cache: models--<org>--<repo>.
    var cacheFolderName: String {
        "models--" + repoID.replacingOccurrences(of: "/", with: "--")
    }
}

struct HistoryItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var sourceText: String
    var translatedText: String
    var source: Language
    var target: Language
    var isFavorite: Bool = false
    var createdAt: Date = Date()
}

@MainActor
final class HistoryStore: ObservableObject {
    @Published var items: [HistoryItem] = []
    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(
            at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("history.json")
        load()
    }

    func load() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            items = decoded
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func add(sourceText: String, translatedText: String,
             source: Language, target: Language) {
        if let first = items.first,
           first.sourceText == sourceText,
           first.translatedText == translatedText {
            return
        }
        items.insert(
            HistoryItem(sourceText: sourceText, translatedText: translatedText,
                        source: source, target: target),
            at: 0)
        if items.count > 200 { items = Array(items.prefix(200)) }
        save()
    }

    func toggleFavorite(_ item: HistoryItem) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isFavorite.toggle()
            save()
        }
    }

    func delete(_ item: HistoryItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clearAll() {
        items = []
        save()
    }
}
