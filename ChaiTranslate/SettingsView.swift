import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var engine: TranslatorEngine

    @State private var selection: ModelOption = .light4bit
    @State private var showSwitchWarning = false
    @State private var currentSizeText: String = "—"

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short)（build \(build)）"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    modelCenterSection
                    engineSection
                    aboutSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .appBackground()
            .navigationTitle("設定")
            .onAppear {
                selection = engine.activeModel
                refreshSize()
            }
            .alert(
                "更換模型將會重新啟動 APP，是否確定？",
                isPresented: $showSwitchWarning
            ) {
                Button("取消", role: .cancel) {}
                Button("確定更換", role: .destructive) {
                    engine.performModelSwitch(to: selection)
                }
            } message: {
                Text("目前的模型檔案會被刪除，APP 會立刻關閉。重新開啟後，請下載新的模型（\(selection.sizeDescription)）。同一時間只保留一個模型，不會佔用雙倍空間。")
            }
        }
    }

    // MARK: - Model center

    private var modelCenterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("模型中心")
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("目前使用")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(engine.activeModel.displayName)
                        .font(.headline)
                    Text(engine.activeModel.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("已下載大小：\(currentSizeText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                ForEach(ModelOption.allCases) { option in
                    Button {
                        selection = option
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(option.displayName)
                                    .foregroundStyle(.primary)
                                Text(option.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(option.sizeDescription)
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            if selection == option {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    showSwitchWarning = true
                } label: {
                    Text("切換模型")
                        .bold()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(selection == engine.activeModel)
                .opacity(selection == engine.activeModel ? 0.45 : 1.0)

                Text("選擇與目前相同的模型時，切換按鈕會保持灰色；選了另一個模型才會亮起。切換後需重新下載，這是為了確保裝置上永遠只留一個模型檔案。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .glassCard()
        }
    }

    // MARK: - Engine guarantee

    private var engineSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("離線保證")
            VStack(spacing: 10) {
                infoRow("推論引擎", value: "MLX（裝置端）")
                infoRow("翻譯來源", value: "下載的模型檔案")
                infoRow("系統內建翻譯", value: "不使用")
                infoRow("網路翻譯", value: "不使用")
                infoRow("網路連線", value: "僅下載模型時")
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(.green)
                    Text("模型下載完成後，開飛航模式也能完整翻譯。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(16)
            .glassCard()
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("關於")
            VStack(spacing: 10) {
                infoRow("版本", value: appVersion)
                infoRow("模型", value: "Qwen3-4B-Instruct-2507")
                infoRow("授權", value: "Apache-2.0")
                Text("ChaiTranslate 是一款完全離線的翻譯 App：所有翻譯都由下載到這台裝置的 AI 模型即時生成，不經過 Apple 內建翻譯，也不上傳到任何伺服器。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .glassCard()
        }
    }

    private func infoRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

    private func refreshSize() {
        let bytes = engine.downloadedSize(engine.activeModel)
        if bytes > 0 {
            currentSizeText = ByteCountFormatter.string(
                fromByteCount: bytes, countStyle: .file)
        } else {
            currentSizeText = "—"
        }
    }
}
