import SwiftUI
import UniformTypeIdentifiers
import CocCore
import CocSystem

public struct HistoryView: View {
    @ObservedObject var store = HistoryStore.shared
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var selection: Set<UUID> = []
    var onRetranslate: (HistoryItem) -> Void

    public init(onRetranslate: @escaping (HistoryItem) -> Void) {
        self.onRetranslate = onRetranslate
    }

    private var filtered: [HistoryItem] {
        store.items.filter { item in
            (!favoritesOnly || item.favorite) &&
            (query.isEmpty || item.source.localizedCaseInsensitiveContains(query) ||
             item.results.contains { $0.text.localizedCaseInsensitiveContains(query) })
        }
    }

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    public var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索原文或译文", text: $query).textFieldStyle(.plain)
                    Picker("", selection: $favoritesOnly) {
                        Text("全部").tag(false)
                        Text("收藏").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(8)
                Divider()
                List(selection: $selection) {
                    ForEach(filtered) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                if item.favorite { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow) }
                                Text(item.source).lineLimit(1).font(.system(size: 13, weight: .medium))
                            }
                            Text(item.results.first?.text ?? "").lineLimit(1).font(.system(size: 12)).foregroundStyle(.secondary)
                            Text("\(Self.df.string(from: item.date)) · \(item.from.displayName) → \(item.to.displayName)")
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 2)
                        .tag(item.id)
                        .contextMenu {
                            Button(item.favorite ? "取消收藏" : "收藏") { store.toggleFavorite(id: item.id) }
                            Button("在翻译窗口中打开") { onRetranslate(item) }
                            Button("复制原文") { Clipboard.copy(item.source) }
                            Divider()
                            Button("删除", role: .destructive) { store.delete(ids: [item.id]) }
                        }
                    }
                }
                .listStyle(.inset)
                .onDeleteCommand { store.delete(ids: selection); selection = [] }
                Divider()
                HStack {
                    Text("\(filtered.count) 条").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Menu("导出") {
                        Button("导出为 Markdown…") { export(markdown: true) }
                        Button("导出为 JSON…") { export(markdown: false) }
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                .padding(8)
            }
            .frame(minWidth: 280, idealWidth: 320)

            detail
                .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 720, minHeight: 460)
    }

    @ViewBuilder
    private var detail: some View {
        if selection.count == 1, let id = selection.first, let item = store.items.first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("\(item.from.displayName) → \(item.to.displayName)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button { store.toggleFavorite(id: item.id) } label: {
                            Label(item.favorite ? "已收藏" : "收藏", systemImage: item.favorite ? "star.fill" : "star")
                        }
                        Button { onRetranslate(item) } label: { Label("重新翻译", systemImage: "arrow.clockwise") }
                    }
                    block(title: "原文", text: item.source, markdown: false)
                    ForEach(Array(item.results.enumerated()), id: \.offset) { _, r in
                        block(title: r.service, text: r.text, markdown: true)
                    }
                }
                .padding(16)
            }
        } else if selection.count > 1 {
            VStack(spacing: 10) {
                Text("已选择 \(selection.count) 条").foregroundStyle(.secondary)
                Button("删除所选", role: .destructive) { store.delete(ids: selection); selection = [] }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text("选择一条记录查看详情").foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func block(title: String, text: String, markdown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button { Clipboard.copy(text); Toast.show("已复制") } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless)
            }
            RichText(text: text, markdown: markdown, fontSize: 14)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
    }

    private func export(markdown: Bool) {
        let list = selection.count > 1 ? filtered.filter { selection.contains($0.id) } : filtered
        let panel = NSSavePanel()
        panel.nameFieldStringValue = markdown ? "Coc-history.md" : "Coc-history.json"
        panel.allowedContentTypes = markdown ? [UTType(filenameExtension: "md") ?? .plainText] : [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if markdown {
                try store.exportMarkdown(list).write(to: url, atomically: true, encoding: .utf8)
            } else {
                let enc = JSONEncoder()
                enc.outputFormatting = [.prettyPrinted]
                enc.dateEncodingStrategy = .iso8601
                try enc.encode(list).write(to: url)
            }
            Toast.show("已导出 \(list.count) 条")
        } catch {
            Toast.show("导出失败：\(error.localizedDescription)", symbol: "xmark.octagon")
        }
    }
}
