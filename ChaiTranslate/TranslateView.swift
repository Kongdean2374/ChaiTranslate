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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerBanner
                    languageBar
                    stylePicker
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
                }
                .padding()
            }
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
        }
    }

    // MARK: - Sections

    private var headerBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "cpu")
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("本地模型推論中")
                    .font(.subheadline.bold())
                Text("\(engine.activeModel.displayName) · 完全離線 · 不經系統/網路翻譯")
                    .font(.caption)
                    .opacity(0.85)
            }
            Spacer()
            Image(systemName: "wifi.slash")
                .font(.subheadline)
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .padding()
        .background(
            LinearGradient(
                colors: [.indigo, .teal],
                startPoint: .topLeading,
                endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16))
    }

    private var languageBar: some View {
        HStack(spacing: 10) {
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
                    .font(.subheadline.bold())
                    .padding(10)
                    .background(Circle().fill(Color(.secondarySystemBackground)))
            }
            languageMenu(selection: $target, options: Language.targetLanguages)
        }
    }

    private func languageMenu(
        selection: Binding<Language>, options: [Language]
    ) -> some View {
        Menu {
            ForEach(options) { language in
                Button(language.rawValue) { selection.wrappedValue = language }
            }
        } label: {
            HStack {
                Text(selection.wrappedValue.rawValue)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 999)
                    .fill(Color(.secondarySystemBackground)))
            .foregroundStyle(.primary)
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
        VStack(spacing: 8) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $input)
                    .frame(minHeight: 120)
                if input.isEmpty {
                    Text("輸入或貼上要翻譯的文字，也可以用拍照、語音輸入…")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }
            HStack(spacing: 14) {
                Button {
                    if let text = UIPasteboard.general.string {
                        input = text
                    }
                } label: {
                    Label("貼上", systemImage: "doc.on.clipboard")
                }
                Button {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        showCamera = true
                    }
                } label: {
                    Label("拍照", systemImage: "camera")
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("相簿", systemImage: "photo")
                }
                Button {
                    dictation.toggle(language: source)
                } label: {
                    Label(
                        dictation.isRecording ? "停止" : "語音",
                        systemImage: dictation.isRecording
                            ? "stop.circle.fill" : "mic")
                }
                .foregroundStyle(dictation.isRecording ? .red : .accentColor)
                Spacer()
                if isRecognizing {
                    ProgressView()
                }
                Text("\(input.count) 字")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !input.isEmpty {
                    Button("清除") {
                        input = ""
                        output = ""
                        stats = ""
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground)))
    }

    private var translateButton: some View {
        Button {
            runTranslation()
        } label: {
            HStack {
                if engine.isTranslating {
                    ProgressView().tint(.white)
                }
                Text(engine.isTranslating ? "翻譯中…" : "翻譯")
                    .bold()
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(
            input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || engine.isTranslating
                || (source != .auto && source == target))
    }

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if output.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("模型思考中…")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(output)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if !stats.isEmpty {
                Text(stats)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !output.isEmpty {
                Divider()
                HStack(spacing: 16) {
                    Button {
                        UIPasteboard.general.string = output
                        copied = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            copied = false
                        }
                    } label: {
                        Label(copied ? "已複製" : "複製",
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    Button {
                        speaker.speak(output, language: target)
                    } label: {
                        Label("朗讀", systemImage: "speaker.wave.2")
                    }
                    Button {
                        showBigText = true
                    } label: {
                        Label("大字展示", systemImage: "textformat.size")
                    }
                    Spacer()
                }
                .font(.subheadline)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground)))
        .animation(.easeInOut(duration: 0.2), value: output.isEmpty)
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
