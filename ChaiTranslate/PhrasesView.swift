import SwiftUI
import UIKit

/// Built-in phrasebook: everyday Traditional Chinese phrases grouped by
/// situation. The phrases themselves are static in-app data; tapping one
/// translates it with the downloaded on-device model (never a system or
/// network translation), shows it big, and reads it aloud.
struct PhrasesView: View {
    @EnvironmentObject private var engine: TranslatorEngine
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var speaker: Speaker

    @State private var target: Language = .en
    @State private var translatingPhrase: String?
    @State private var bigText: String = ""
    @State private var showBigText = false
    @State private var errorNote: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    languageBar
                    if let errorNote {
                        Text(errorNote)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    ForEach(Self.categories) { category in
                        categorySection(category)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .appBackground()
            .navigationTitle("常用句")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showBigText) {
                BigTextView(text: bigText)
            }
        }
    }

    // MARK: - Language bar (same style as the translate page)

    private var languageBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(Language.zhTW.rawValue)
                    .lineLimit(1)
                Spacer()
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 38, height: 38)
                .glassEffect(.regular, in: Circle())
            targetMenu
        }
        .padding(8)
        .glassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var targetMenu: some View {
        Menu {
            ForEach(Language.targetLanguages) { language in
                Button(language.rawValue) { target = language }
            }
        } label: {
            HStack(spacing: 6) {
                Text(target.rawValue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
    }

    // MARK: - Categories

    private func categorySection(_ category: PhraseCategory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(category.title)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: category.systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.indigo, .teal],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing))
                    Text(category.title)
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 6)
                ForEach(category.phrases, id: \.self) { phrase in
                    Divider()
                    phraseRow(phrase)
                }
            }
            .padding(16)
            .glassCard()
        }
    }

    private func phraseRow(_ phrase: String) -> some View {
        Button {
            activate(phrase)
        } label: {
            HStack(spacing: 10) {
                Text(phrase)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Spacer()
                if translatingPhrase == phrase {
                    ProgressView()
                } else {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(engine.isTranslating)
    }

    // MARK: - Action

    /// Translate the phrase with the local model, show it big, speak it.
    /// When the target is Traditional Chinese itself, the phrase is shown
    /// and spoken as-is — no model call needed.
    private func activate(_ phrase: String) {
        errorNote = nil
        if target == .zhTW {
            bigText = phrase
            showBigText = true
            speaker.speak(phrase, language: .zhTW)
            return
        }
        guard !engine.isTranslating else { return }
        translatingPhrase = phrase
        let to = target
        Task {
            let result = await engine.translateStream(
                phrase, from: .zhTW, to: to, style: .standard,
                onChunk: { _ in }, onStats: { _ in })
            translatingPhrase = nil
            if let result {
                history.add(
                    sourceText: phrase, translatedText: result,
                    source: .zhTW, target: to)
                bigText = result
                showBigText = true
                speaker.speak(result, language: to)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } else {
                errorNote = "翻譯失敗，請再試一次。"
            }
        }
    }

    // MARK: - Static phrase data

    struct PhraseCategory: Identifiable {
        var id: String { title }
        let title: String
        let systemImage: String
        let phrases: [String]
    }

    static let categories: [PhraseCategory] = [
        PhraseCategory(
            title: "打招呼", systemImage: "hand.wave.fill",
            phrases: [
                "你好，很高興見到你",
                "請問",
                "不好意思，打擾一下",
                "謝謝你的幫忙",
                "我來自台灣",
                "我們可以合照嗎？",
                "再見，祝你有美好的一天",
            ]),
        PhraseCategory(
            title: "問路", systemImage: "signpost.right.fill",
            phrases: [
                "請問，這個地方怎麼走？",
                "洗手間在哪裡？",
                "可以在地圖上指給我看嗎？",
                "從這裡走路要多久？",
                "我迷路了，可以幫我嗎？",
                "這附近有捷運站嗎？",
            ]),
        PhraseCategory(
            title: "餐廳", systemImage: "fork.knife",
            phrases: [
                "我有訂位，一共兩位",
                "請給我菜單",
                "我想點這個",
                "不要辣，謝謝",
                "我對蝦子和螃蟹過敏，餐點裡不能有",
                "有素食的選擇嗎？",
                "買單，謝謝",
                "很好吃，謝謝",
            ]),
        PhraseCategory(
            title: "住宿", systemImage: "bed.double.fill",
            phrases: [
                "我要辦理入住",
                "我有訂房",
                "房間的 Wi-Fi 密碼是什麼？",
                "早餐是幾點開始？",
                "可以延後到中午退房嗎？",
                "冷氣好像不太冷，可以幫我看一下嗎？",
            ]),
        PhraseCategory(
            title: "購物", systemImage: "bag.fill",
            phrases: [
                "這個多少錢？",
                "太貴了，可以便宜一點嗎？",
                "我先看看就好，謝謝",
                "有其他顏色或尺寸嗎？",
                "可以刷卡嗎？",
                "我要買這個，謝謝",
            ]),
        PhraseCategory(
            title: "交通", systemImage: "tram.fill",
            phrases: [
                "請載我到這個地址",
                "在前面路口停就好",
                "到機場大概要多久？",
                "這班車有到市中心嗎？",
                "我要在下一站下車",
                "請開慢一點，謝謝",
            ]),
        PhraseCategory(
            title: "緊急求助", systemImage: "cross.case.fill",
            phrases: [
                "請幫幫我！",
                "請幫我叫救護車",
                "請幫我報警",
                "我需要去最近的醫院",
                "我的護照不見了",
                "我跟朋友走散了，可以借電話嗎？",
            ]),
        PhraseCategory(
            title: "看醫生", systemImage: "stethoscope",
            phrases: [
                "我身體不舒服",
                "我從昨天開始發燒",
                "這裡會痛",
                "我對蝦蟹過敏",
                "我有買旅遊保險",
                "請問藥局在哪裡？",
            ]),
    ]
}
