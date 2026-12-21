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
            VStack(spacing: 12) {
                Picker("篩選", selection: $filterFavorites) {
                    Text("全部").tag(false)
                    Text("收藏").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                content
            }
            .appBackground()
            .navigationTitle("歷史紀錄")
            .searchable(text: $searchText, prompt: "搜尋紀錄")
            .toolbar {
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

    @ViewBuilder
    private var content: some View {
        if history.items.isEmpty {
            ContentUnavailableView(
                "還沒有翻譯紀錄",
                systemImage: "clock.arrow.circlepath",
                description: Text("翻過的句子會自動存在這裡，全部只存這台裝置。"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if visibleItems.isEmpty {
            ContentUnavailableView(
                "沒有符合的紀錄",
                systemImage: "magnifyingglass",
                description: Text("換個關鍵字，或切換到「全部」看看。"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(visibleItems) { item in
                        row(item)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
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
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 20)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture { selected = item }
        .contextMenu {
            Button {
                history.toggleFavorite(item)
            } label: {
                Label(
                    item.isFavorite ? "取消收藏" : "收藏",
                    systemImage: item.isFavorite ? "star.slash" : "star")
            }
            Button {
                UIPasteboard.general.string = item.translatedText
            } label: {
                Label("複製譯文", systemImage: "doc.on.doc")
            }
            Button(role: .destructive) {
                history.delete(item)
            } label: {
                Label("刪除", systemImage: "trash")
            }
        }
    }

    private func detailSheet(_ item: HistoryItem) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(item.source.rawValue) → \(item.target.rawValue)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .padding(.leading, 6)

                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel("原文")
                        Text(item.sourceText)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .glassCard(cornerRadius: 20)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel("譯文")
                        Text(item.translatedText)
                            .font(.body.bold())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .glassCard(cornerRadius: 20)
                    }

                    HStack(spacing: 10) {
                        ChipButton(title: "複製譯文", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = item.translatedText
                        }
                        ChipButton(title: "朗讀", systemImage: "speaker.wave.2") {
                            speaker.speak(item.translatedText, language: item.target)
                        }
                        Spacer()
                    }

                    Text(item.createdAt.formatted(
                        date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 6)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .appBackground()
            .navigationTitle("紀錄詳情")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
