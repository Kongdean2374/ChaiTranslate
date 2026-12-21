import SwiftUI
import UIKit

/// Face-to-face conversation mode: two languages, alternating turns.
/// Every turn is translated by the local model, shown big, and can be
/// spoken aloud for the other person.
struct ConversationView: View {
    @EnvironmentObject private var engine: TranslatorEngine
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var speaker: Speaker

    struct Turn: Identifiable {
        var id = UUID()
        var fromMe: Bool
        var original: String
        var translated: String
        var targetLanguage: Language
    }

    @State private var myLanguage: Language = .zhTW
    @State private var theirLanguage: Language = .en
    @State private var turns: [Turn] = []
    @State private var draft: String = ""
    @State private var speakerSideIsMe = true
    @State private var autoSpeak = true
    @State private var bigText: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                languageHeader
                Divider()
                turnsList
                inputBar
            }
            .navigationTitle("雙向對話")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle("自動朗讀譯文", isOn: $autoSpeak)
                        Button(role: .destructive) {
                            turns = []
                        } label: {
                            Label("清除對話", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(item: Binding(
                get: { bigText.map { BigTextItem(text: $0) } },
                set: { bigText = $0?.text })
            ) { item in
                BigTextView(text: item.text)
            }
        }
    }

    private struct BigTextItem: Identifiable {
        var id = UUID()
        var text: String
    }

    private var languageHeader: some View {
        HStack(spacing: 10) {
            VStack(spacing: 2) {
                Text("我")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                languageMenu(selection: $myLanguage)
            }
            Button {
                withAnimation {
                    swap(&myLanguage, &theirLanguage)
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .padding(8)
                    .background(Circle().fill(Color(.secondarySystemBackground)))
            }
            VStack(spacing: 2) {
                Text("對方")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                languageMenu(selection: $theirLanguage)
            }
        }
        .padding()
    }

    private func languageMenu(selection: Binding<Language>) -> some View {
        Menu {
            ForEach(Language.targetLanguages) { language in
                Button(language.rawValue) { selection.wrappedValue = language }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selection.wrappedValue.rawValue)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 999)
                    .fill(Color(.secondarySystemBackground)))
            .foregroundStyle(.primary)
        }
    }

    private var turnsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if turns.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.largeTitle)
                                .foregroundStyle(.tertiary)
                            Text("選好下面的發話方，輸入一句話，\n它會翻好並唸給對方聽。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 60)
                    }
                    ForEach(turns) { turn in
                        turnCard(turn)
                            .id(turn.id)
                    }
                }
                .padding()
            }
            .onChange(of: turns.count) { _, _ in
                if let last = turns.last {
                    withAnimation {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func turnCard(_ turn: Turn) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(turn.fromMe ? "我" : "對方")
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(
                            turn.fromMe ? Color.indigo : Color.teal))
                    .foregroundStyle(.white)
                Spacer()
            }
            Text(turn.original)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(turn.translated)
                .font(.title3.bold())
                .textSelection(.enabled)
            HStack(spacing: 16) {
                Button {
                    speaker.speak(turn.translated, language: turn.targetLanguage)
                } label: {
                    Label("朗讀", systemImage: "speaker.wave.2")
                }
                Button {
                    bigText = turn.translated
                } label: {
                    Label("大字展示", systemImage: "textformat.size")
                }
                Spacer()
            }
            .font(.subheadline)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground)))
    }

    private var inputBar: some View {
        VStack(spacing: 10) {
            Picker("發話方", selection: $speakerSideIsMe) {
                Text("我說 \(myLanguage.rawValue)").tag(true)
                Text("對方說 \(theirLanguage.rawValue)").tag(false)
            }
            .pickerStyle(.segmented)
            HStack(spacing: 10) {
                TextField("輸入這一句…", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                Button {
                    send()
                } label: {
                    if engine.isTranslating {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title)
                    }
                }
                .disabled(
                    draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || engine.isTranslating)
            }
        }
        .padding()
        .background(Color(.systemBackground))
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let fromMe = speakerSideIsMe
        let from = fromMe ? myLanguage : theirLanguage
        let to = fromMe ? theirLanguage : myLanguage
        draft = ""
        Task {
            let result = await engine.translateStream(
                text, from: from, to: to, style: .standard,
                onChunk: { _ in }, onStats: { _ in })
            guard let result else { return }
            let turn = Turn(
                fromMe: fromMe, original: text, translated: result,
                targetLanguage: to)
            turns.append(turn)
            history.add(
                sourceText: text, translatedText: result, source: from, target: to)
            if autoSpeak {
                speaker.speak(result, language: to)
            }
            speakerSideIsMe = !fromMe
        }
    }
}
