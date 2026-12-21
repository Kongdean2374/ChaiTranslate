import SwiftUI

struct ContentView: View {
    @StateObject private var engine = TranslatorEngine()
    @StateObject private var history = HistoryStore()
    @StateObject private var speaker = Speaker()

    var body: some View {
        Group {
            switch engine.loadState {
            case .ready:
                mainTabs
            case .failed(let message):
                failureView(message)
            case .needsDownload, .downloading, .loading:
                downloadView
            }
        }
        .appBackground()
        .preferredColorScheme(.dark)
        .task {
            await engine.startLoadIfNeeded()
        }
        .environmentObject(engine)
        .environmentObject(history)
        .environmentObject(speaker)
    }

    private var mainTabs: some View {
        TabView {
            TranslateView()
                .tabItem { Label("翻譯", systemImage: "character.bubble") }
            ConversationView()
                .tabItem { Label("對話", systemImage: "bubble.left.and.bubble.right") }
            PhrasesView()
                .tabItem { Label("常用句", systemImage: "text.book.closed") }
            HistoryView()
                .tabItem { Label("紀錄", systemImage: "clock.arrow.circlepath") }
            SettingsView()
                .tabItem { Label("設定", systemImage: "gearshape") }
        }
    }

    // MARK: - First-run / model download

    private var downloadView: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 14) {
                    Image(systemName: "character.bubble.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.indigo, .teal],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing))
                        .frame(width: 84, height: 84)
                        .glassEffect(.regular, in: Circle())
                    Text("離線翻譯")
                        .font(.largeTitle.bold())
                    Text("翻譯全程由這台裝置裡的 AI 模型完成。\n不使用系統內建翻譯、不連網路翻譯，下載完模型後開飛航模式也能翻。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 44)

                VStack(spacing: 12) {
                    ForEach(ModelOption.allCases) { option in
                        modelChoiceCard(option)
                    }
                }

                Group {
                    switch engine.loadState {
                    case .downloading(let fraction):
                        VStack(spacing: 10) {
                            ProgressView(value: fraction) {
                                Text("下載模型中… \(Int(fraction * 100))%")
                                    .font(.subheadline.weight(.medium))
                            }
                            .tint(.indigo)
                            Text(engine.activeModel.sizeDescription + " · 請使用 Wi-Fi 下載")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(18)
                        .glassCard(cornerRadius: 22)
                    case .loading:
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("載入模型中…")
                        }
                        .padding(18)
                        .glassCard(cornerRadius: 22)
                    default:
                        Button {
                            Task { await engine.loadModel() }
                        } label: {
                            Text("下載 \(engine.activeModel.displayName)模型")
                                .bold()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .tint(.indigo)
                    }
                }

                Text("模型由 Hugging Face 下載，之後完全離線使用。\n切換模型時，舊模型會被刪除、只保留一個，不浪費空間。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 20)
        }
    }

    private func modelChoiceCard(_ option: ModelOption) -> some View {
        let isSelected = engine.activeModel == option
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                engine.chooseModelForDownload(option)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.indigo : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(option.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Text(option.sizeDescription)
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .glassEffect(
                .regular.tint(.indigo.opacity(isSelected ? 0.30 : 0)),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(engine.loadState != .needsDownload)
    }

    private func failureView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundStyle(.orange)
                .frame(width: 84, height: 84)
                .glassEffect(.regular, in: Circle())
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
            .buttonStyle(.glassProminent)
            .tint(.indigo)
            Spacer()
        }
    }
}
