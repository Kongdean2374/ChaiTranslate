import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var engine = TranslatorEngine()
    @State private var source: Language = .zhTW
    @State private var target: Language = .en
    @State private var input: String = ""
    @State private var output: String = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Group {
                switch engine.loadState {
                case .ready:
                    translatorView
                case .failed(let message):
                    failureView(message)
                case .notLoaded, .downloading:
                    downloadView
                }
            }
            .navigationTitle("離線翻譯")
        }
    }

    // MARK: - Download / loading

    private var downloadView: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "character.bubble")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("完全離線的 AI 翻譯")
                .font(.title3.bold())
            Text("第一次使用需要下載翻譯模型（約 2.2 GB），請在 Wi-Fi 環境下載。下載完成後，之後翻譯都不需要網路。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if case .downloading(let fraction) = engine.loadState {
                ProgressView(value: fraction) {
                    Text("下載模型中… \(Int(fraction * 100))%")
                        .font(.subheadline)
                }
                .padding(.horizontal, 48)
            } else {
                Button {
                    Task { await engine.loadModel() }
                } label: {
                    Text("下載模型")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 48)
            }
            Spacer()
        }
    }

    private func failureView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 44))
                .foregroundStyle(.orange)
            Text("模型載入失敗")
                .font(.title3.bold())
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("重試") {
                Task { await engine.loadModel() }
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    // MARK: - Translator

    private var translatorView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Picker("來源語言", selection: $source) {
                    ForEach(Language.allCases) { language in
                        Text(language.rawValue).tag(language)
                    }
                }
                .pickerStyle(.menu)

                Button {
                    swap(&source, &target)
                    if !output.isEmpty {
                        input = output
                        output = ""
                    }
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .buttonStyle(.bordered)

                Picker("目標語言", selection: $target) {
                    ForEach(Language.allCases) { language in
                        Text(language.rawValue).tag(language)
                    }
                }
                .pickerStyle(.menu)
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $input)
                    .frame(minHeight: 130)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.3))
                    )
                if input.isEmpty {
                    Text("輸入要翻譯的文字…")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }

            HStack {
                if !input.isEmpty {
                    Button("清除") {
                        input = ""
                        output = ""
                    }
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    runTranslation()
                } label: {
                    if engine.isTranslating {
                        ProgressView()
                    } else {
                        Text("翻譯")
                            .bold()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || engine.isTranslating || source == target)
            }
            if source == target {
                Text("來源與目標語言相同，換一個目標語言吧。")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            Divider()

            ZStack(alignment: .topLeading) {
                ScrollView {
                    Text(output.isEmpty ? "" : output)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(maxHeight: .infinity)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.3))
                )
                if output.isEmpty {
                    Text("譯文會出現在這裡")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }

            if let error = engine.translateError {
                Text("翻譯失敗：\(error)")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if !output.isEmpty {
                Button {
                    UIPasteboard.general.string = output
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Label(copied ? "已複製" : "複製譯文",
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
    }

    private func runTranslation() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            if let result = await engine.translate(text, from: source, to: target) {
                output = result
            }
        }
    }
}
