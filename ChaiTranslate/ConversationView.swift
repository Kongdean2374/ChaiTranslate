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

    @StateObject private var dictation = Dictation()
    @FocusState private var draftFocused: Bool
    /// Which side the in-progress voice recording belongs to (true = me).
    @State private var voiceSide: Bool?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                languageHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                turnsList
                inputBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 14)
            }
            .appBackground()
            .onTapGesture { draftFocused = false }
            .onChange(of: dictation.isRecording) { wasRecording, isNow in
                if wasRecording && !isNow {
                    finishVoiceTurn()
                }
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
        HStack(alignment: .bottom, spacing: 8) {
            VStack(spacing: 3) {
                Text("我")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                languageMenu(selection: $myLanguage)
            }
            Button {
                withAnimation {
                    swap(&myLanguage, &theirLanguage)
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 34)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 2)
            VStack(spacing: 3) {
                Text("對方")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                languageMenu(selection: $theirLanguage)
            }
        }
        .padding(10)
        .glassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func languageMenu(selection: Binding<Language>) -> some View {
        Menu {
            ForEach(Language.targetLanguages) { language in
                Button(language.rawValue) { selection.wrappedValue = language }
            }
        } label: {
            HStack(spacing: 5) {
                Text(selection.wrappedValue.rawValue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
    }

    private var turnsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if turns.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.system(size: 40))
                                .foregroundStyle(.tertiary)
                            Text("點下面的麥克風用說的，或打字輸入，\n它會翻好並唸給對方聽。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 70)
                    }
                    ForEach(turns) { turn in
                        turnBubble(turn)
                            .id(turn.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: turns.count) { _, _ in
                if let last = turns.last {
                    withAnimation {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func turnBubble(_ turn: Turn) -> some View {
        HStack {
            if turn.fromMe { Spacer(minLength: 36) }
            VStack(alignment: .leading, spacing: 8) {
                Text(turn.fromMe ? "我" : "對方")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(
                            turn.fromMe ? Color.indigo : Color.teal))
                    .foregroundStyle(.white)
                Text(turn.original)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(turn.translated)
                    .font(.title3.bold())
                    .textSelection(.enabled)
                HStack(spacing: 10) {
                    ChipButton(title: "朗讀", systemImage: "speaker.wave.2") {
                        speaker.speak(turn.translated, language: turn.targetLanguage)
                    }
                    ChipButton(title: "大字展示", systemImage: "textformat.size") {
                        bigText = turn.translated
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(
                .regular.tint(
                    (turn.fromMe ? Color.indigo : Color.teal).opacity(0.25)),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            if !turn.fromMe { Spacer(minLength: 36) }
        }
    }

    private var inputBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                voiceButton(sideIsMe: true)
                voiceButton(sideIsMe: false)
            }
            if dictation.isRecording {
                HStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.red)
                        .symbolEffect(
                            .pulse, options: .repeating, isActive: true)
                    Text(
                        dictation.transcript.isEmpty
                            ? "正在聆聽…"
                            : dictation.transcript)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
            }
            Picker("發話方", selection: $speakerSideIsMe) {
                Text("我說 \(myLanguage.rawValue)").tag(true)
                Text("對方說 \(theirLanguage.rawValue)").tag(false)
            }
            .pickerStyle(.segmented)
            HStack(alignment: .bottom, spacing: 10) {
                TextField("輸入這一句…", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($draftFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .glassEffect(.regular, in: Capsule())
                Button {
                    send()
                } label: {
                    if engine.isTranslating {
                        ProgressView()
                            .frame(width: 42, height: 42)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 42, height: 42)
                    }
                }
                .buttonStyle(.glassProminent)
                .tint(.indigo)
                .clipShape(Circle())
                .disabled(
                    draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || engine.isTranslating)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    // MARK: - Voice mode

    private func voiceButton(sideIsMe: Bool) -> some View {
        let language = sideIsMe ? myLanguage : theirLanguage
        let isActive = dictation.isRecording && voiceSide == sideIsMe
        let isDisabled = engine.isTranslating
            || (dictation.isRecording && voiceSide != sideIsMe)
        return Button {
            tapVoiceButton(sideIsMe: sideIsMe)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: isActive ? "waveform" : "mic.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .symbolEffect(
                        .pulse, options: .repeating, isActive: isActive)
                Text(isActive ? "聆聽中…點按結束" : (sideIsMe ? "我說" : "對方說"))
                    .font(.caption.bold())
                    .lineLimit(1)
                Text(language.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .glassEffect(
                .regular.tint(
                    (sideIsMe ? Color.indigo : Color.teal)
                        .opacity(isActive ? 0.45 : 0.18)),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled && !isActive ? 0.5 : 1)
    }

    private func tapVoiceButton(sideIsMe: Bool) {
        if dictation.isRecording {
            // Tapping the side that is recording ends the turn; the
            // transcript is submitted by finishVoiceTurn().
            if voiceSide == sideIsMe {
                dictation.stop()
            }
            return
        }
        voiceSide = sideIsMe
        speakerSideIsMe = sideIsMe
        dictation.toggle(language: sideIsMe ? myLanguage : theirLanguage)
    }

    /// Runs when a voice recording stops: translate what was heard, speak
    /// the translation aloud, and hand the floor to the other side
    /// (submit() flips the speaker side, like a typed turn).
    private func finishVoiceTurn() {
        guard let side = voiceSide else { return }
        voiceSide = nil
        let text = dictation.transcript
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !engine.isTranslating else { return }
        submit(text: text, fromMe: side)
    }

    // MARK: - Sending

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let fromMe = speakerSideIsMe
        draft = ""
        submit(text: text, fromMe: fromMe)
    }

    private func submit(text: String, fromMe: Bool) {
        let from = fromMe ? myLanguage : theirLanguage
        let to = fromMe ? theirLanguage : myLanguage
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
