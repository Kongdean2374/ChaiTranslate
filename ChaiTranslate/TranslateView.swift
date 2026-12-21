import PhotosUI
import SwiftUI
import UIKit

struct TranslateView: View {
    @EnvironmentObject private var engine: TranslatorEngine
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var speaker: Speaker

    @State private var source: Language = .zhTW
    @State private var target: Language = .en
    @State private var style: ToneStyle = .standard
    @State private var input: String = ""
    @State private var output: String = ""
    @State private var stats: String = ""
    @State private var errorNote: String?
    @State private var copied = false
    @State private var showBigText = false
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isRecognizing = false
    @StateObject private var dictation = Dictation()

    @FocusState private var inputFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPhotoPicker = false
    @State private var clipboardCandidate: String?
    @State private var dismissedClipboardText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statusCapsule
                    languageBar
                    stylePicker
                    if let clipboardCandidate {
                        clipboardBanner(clipboardCandidate)
                    }
                    inputCard
                    translateButton
                    if !output.isEmpty || engine.isTranslating {
                        outputCard
                    }
                    if let errorNote {
                        Text(errorNote)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    if output.isEmpty && !engine.isTranslating {
                        recentSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 20)
                .onTapGesture { inputFocused = false }
            }
            .appBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("離線翻譯")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showBigText) {
                BigTextView(text: output)
            }
            .sheet(isPresented: $showCamera) {
                ImagePicker(sourceType: .camera) { image in
                    runOCR(on: image)
                }
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        runOCR(on: image)
                    }
                    photoItem = nil
                }
            }
            .onChange(of: dictation.transcript) { _, newValue in
                if dictation.isRecording {
                    input = newValue
                }
            }
            .photosPicker(
                isPresented: $showPhotoPicker,
                selection: $photoItem, matching: .images)
            .onAppear { checkClipboard() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { checkClipboard() }
            }
            .onChange(of: input) { _, newValue in
                if newValue == clipboardCandidate {
                    clipboardCandidate = nil
                }
            }
        }
    }

    // MARK: - Sections

    private var statusCapsule: some View {
        HStack(spacing: 10) {
            Image(systemName: "cpu")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.indigo, .teal],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing))
            VStack(alignment: .leading, spacing: 1) {
                Text("本地模型推論中")
                    .font(.caption.bold())
                Text("\(engine.activeModel.displayName) · 完全離線 · 不經系統/網路翻譯")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "wifi.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: Capsule())
    }

    private var languageBar: some View {
        HStack(spacing: 8) {
            languageMenu(selection: $source, options: Language.allCases)
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                    swap(&source, &target)
                }
                if source == .auto { source = .zhTW }
                if !output.isEmpty {
                    input = output
                    output = ""
                    stats = ""
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            languageMenu(selection: $target, options: Language.targetLanguages)
        }
        .padding(8)
        .glassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func languageMenu(
        selection: Binding<Language>, options: [Language]
    ) -> some View {
        Menu {
            ForEach(options) { language in
                Button(language.rawValue) { selection.wrappedValue = language }
            }
        } label: {
            HStack(spacing: 6) {
                Text(selection.wrappedValue.rawValue)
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

    private var stylePicker: some View {
        Picker("翻譯風格", selection: $style) {
            ForEach(ToneStyle.allCases) { tone in
                Text(tone.rawValue).tag(tone)
            }
        }
        .pickerStyle(.segmented)
    }

    private var inputCard: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $input)
                    .frame(minHeight: 118)
                    .scrollContentBackground(.hidden)
                    .focused($inputFocused)
                if input.isEmpty {
                    Text("輸入或貼上要翻譯的文字，也可以用拍照、語音輸入…")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }
            HStack(alignment: .top, spacing: 4) {
                ToolButton(title: "貼上", systemImage: "doc.on.clipboard") {
                    if let text = UIPasteboard.general.string {
                        input = text
                    }
                }
                ToolButton(title: "拍照", systemImage: "camera") {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        showCamera = true
                    }
                }
                ToolButton(title: "相簿", systemImage: "photo") {
                    showPhotoPicker = true
                }
                ToolButton(
                    title: dictation.isRecording ? "停止" : "語音",
                    systemImage: dictation.isRecording ? "stop.circle.fill" : "mic",
                    tint: dictation.isRecording ? .red : .primary
                ) {
                    dictation.toggle(language: source)
                }
                VStack(spacing: 6) {
                    if isRecognizing {
                        ProgressView()
                            .frame(width: 40, height: 40)
                    } else {
                        Text("\(input.count)")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 40, height: 40)
                    }
                    Text("字數")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            if !input.isEmpty {
                HStack {
                    Spacer()
                    Button("清除全部") {
                        input = ""
                        output = ""
                        stats = ""
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private var translateButton: some View {
        Button {
            runTranslation()
        } label: {
            HStack(spacing: 8) {
                if engine.isTranslating {
                    ProgressView().tint(.white)
                }
                Text(engine.isTranslating ? "翻譯中…" : "翻譯")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .tint(.indigo)
        .disabled(
            input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || engine.isTranslating
                || (source != .auto && source == target))
    }

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("譯文")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                if !stats.isEmpty {
                    Text(stats)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            if output.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("模型思考中…")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(output)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if !output.isEmpty {
                HStack(spacing: 10) {
                    ChipButton(
                        title: copied ? "已複製" : "複製",
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    ) {
                        UIPasteboard.general.string = output
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            copied = false
                        }
                    }
                    ChipButton(title: "朗讀", systemImage: "speaker.wave.2") {
                        speaker.speak(output, language: target)
                    }
                    ChipButton(title: "大字展示", systemImage: "textformat.size") {
                        showBigText = true
                    }
                    Spacer()
                }
            }
        }
        .padding(16)
        .glassCard()
        .animation(.easeInOut(duration: 0.2), value: output.isEmpty)
    }

    // MARK: - Clipboard suggestion

    private func clipboardBanner(_ candidate: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("偵測到剪貼簿文字：\(String(candidate.prefix(20)))\(candidate.count > 20 ? "…" : "")")
                .font(.caption)
                .lineLimit(1)
            Spacer()
            Button("帶入") {
                input = candidate
                dismissedClipboardText = candidate
                clipboardCandidate = nil
                inputFocused = true
            }
            .font(.caption.bold())
            Button {
                dismissedClipboardText = candidate
                clipboardCandidate = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: Capsule())
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func checkClipboard() {
        guard UIPasteboard.general.hasStrings,
              let text = UIPasteboard.general.string else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if text == input || text == dismissedClipboardText
            || text == clipboardCandidate {
            return
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            clipboardCandidate = text
        }
    }

    // MARK: - Recent history quick access

    @ViewBuilder
    private var recentSection: some View {
        if !history.items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("最近紀錄")
                VStack(spacing: 10) {
                    ForEach(history.items.prefix(3)) { item in
                        recentRow(item)
                    }
                }
            }
        }
    }

    private func recentRow(_ item: HistoryItem) -> some View {
        Button {
            input = item.sourceText
            output = item.translatedText
            stats = ""
            errorNote = nil
            if item.source != .auto { source = item.source }
            target = item.target
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(item.source.rawValue) → \(item.target.rawValue)")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                    Text(item.sourceText)
                        .font(.subheadline)
                        .lineLimit(1)
                    Text(item.translatedText)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 18)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func runTranslation() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        output = ""
        stats = ""
        errorNote = nil
        let from = source
        let to = target
        let tone = style
        Task {
            let result = await engine.translateStream(
                text, from: from, to: to, style: tone,
                onChunk: { partial in output = partial },
                onStats: { line in stats = line })
            if let result {
                output = result
                history.add(
                    sourceText: text, translatedText: result,
                    source: from, target: to)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            } else {
                errorNote = "翻譯失敗，請再試一次。"
            }
        }
    }

    private func runOCR(on image: UIImage) {
        isRecognizing = true
        let languages = source == .auto
            ? ["zh-Hant", "en-US", "ja-JP", "ko-KR"]
            : [source.visionLanguage]
        Task {
            if let text = await OCRHelper.recognizeText(
                in: image, languages: languages), !text.isEmpty {
                input = text
            } else {
                errorNote = "沒有在照片裡辨識到文字，換一張試試。"
            }
            isRecognizing = false
        }
    }
}
