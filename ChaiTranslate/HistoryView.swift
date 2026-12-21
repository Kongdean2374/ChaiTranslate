import SwiftUI
import UIKit

struct HistoryView: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var speaker: Speaker

    @State private var filterFavorites = false
    @State private var searchText = ""
    @State private var selected: HistoryItem?
    @State private var showClearConfirm = false

    private var visibleItems: [HistoryItem] {
        history.items.filter { item in
            if filterFavorites && !item.isFavorite { return false }
            if !searchText.isEmpty {
                return item.sourceText.localizedCaseInsensitiveContains(searchText)
                    || item.translatedText.localizedCaseInsensitiveContains(searchText)
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if history.items.isEmpty {
                    ContentUnavailableView(
                        "還沒有翻譯紀錄",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("翻過的句子會自動存在這裡，全部只存這台裝置。"))
                } else {
                    List {
                        ForEach(visibleItems) { item in
                            row(item)
                                .contentShape(Rectangle())
                                .onTapGesture { selected = item }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        history.delete(item)
                                    } label: {
                                        Label("刪除", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("歷史紀錄")
            .searchable(text: $searchText, prompt: "搜尋紀錄")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Picker("篩選", selection: $filterFavorites) {
                        Text("全部").tag(false)
                        Text("收藏").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 130)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(history.items.isEmpty)
                }
            }
            .confirmationDialog(
                "要清除全部翻譯紀錄嗎？",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("全部清除", role: .destructive) {
                    history.clearAll()
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: $selected) { item in
                detailSheet(item)
            }
        }
    }

    private func row(_ item: HistoryItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(item.source.rawValue) → \(item.target.rawValue)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text(item.sourceText)
                    .font(.subheadline)
                    .lineLimit(1)
                Text(item.translatedText)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                history.toggleFavorite(item)
            } label: {
                Image(systemName: item.isFavorite ? "star.fill" : "star")
                    .foregroundStyle(item.isFavorite ? .yellow : .secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private func detailSheet(_ item: HistoryItem) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(item.source.rawValue) → \(item.target.rawValue)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("原文")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Text(item.sourceText)
                            .textSelection(.enabled)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("譯文")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Text(item.translatedText)
                            .font(.body.bold())
                            .textSelection(.enabled)
                    }
                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = item.translatedText
                        } label: {
                            Label("複製譯文", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                        Button {
                            speaker.speak(item.translatedText, language: item.target)
                        } label: {
                            Label("朗讀", systemImage: "speaker.wave.2")
                        }
                        .buttonStyle(.bordered)
                    }
                    Text(item.createdAt.formatted(
                        date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("紀錄詳情")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
