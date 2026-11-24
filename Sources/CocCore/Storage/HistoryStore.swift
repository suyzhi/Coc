import Foundation
import Combine

@MainActor
public final class HistoryStore: ObservableObject {
    public static let shared = HistoryStore()

    @Published public private(set) var items: [HistoryItem] = []
    private let storageURL: URL
    private var saveWork: DispatchWorkItem?

    public init(storageURL: URL = AppPaths.history) {
        self.storageURL = storageURL
        if let raw = try? Data(contentsOf: storageURL) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            items = (try? dec.decode([HistoryItem].self, from: raw)) ?? []
        }
    }

    /// 新增或更新一条记录（同一次翻译流式完成后会多次更新同一 id）。
    public func upsert(_ item: HistoryItem) {
        let settings = AppSettings.shared.data
        upsert(item, enabled: settings.historyEnabled, limit: settings.historyLimit)
    }

    /// 新增或更新一条记录，显式传入开关与条数上限（便于测试与解耦）。
    public func upsert(_ item: HistoryItem, enabled: Bool, limit: Int) {
        guard enabled else { return }
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            var merged = item
            merged.favorite = items[idx].favorite
            items[idx] = merged
        } else {
            // 相同原文的旧记录移除（保留收藏状态），避免重复堆积
            var fav = item.favorite
            if let dup = items.firstIndex(where: { $0.source == item.source }) {
                fav = fav || items[dup].favorite
                items.remove(at: dup)
            }
            var newItem = item
            newItem.favorite = fav
            items.insert(newItem, at: 0)
        }
        trim(limit: limit)
        scheduleSave()
    }

    public func toggleFavorite(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].favorite.toggle()
        scheduleSave()
    }

    public func setFavorite(id: UUID, _ value: Bool) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].favorite = value
        scheduleSave()
    }

    public func isFavorite(id: UUID) -> Bool { items.first { $0.id == id }?.favorite ?? false }

    public func delete(ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    public func clear(keepFavorites: Bool) {
        items.removeAll { !keepFavorites || !$0.favorite }
        scheduleSave()
    }

    private func trim(limit: Int) {
        guard items.count > limit else { return }
        // 超出上限时优先淘汰非收藏的最旧记录
        var overflow = items.count - limit
        var i = items.count - 1
        while overflow > 0 && i >= 0 {
            if !items[i].favorite { items.remove(at: i); overflow -= 1 }
            i -= 1
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    public func saveNow() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let raw = try? enc.encode(items) {
            try? FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? raw.write(to: storageURL, options: .atomic)
        }
    }

    public func exportMarkdown(_ list: [HistoryItem]) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        var out = "# Coc 翻译记录\n\n"
        for item in list {
            out += "## \(item.favorite ? "⭐️ " : "")\(df.string(from: item.date))  \(item.from.displayName) → \(item.to.displayName)\n\n"
            out += item.source.split(separator: "\n", omittingEmptySubsequences: false).map { "> \($0)" }.joined(separator: "\n") + "\n\n"
            for r in item.results {
                out += "**\(r.service)**\n\n\(r.text)\n\n"
            }
            out += "---\n\n"
        }
        return out
    }
}
