import Foundation
import Combine

@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var items: [HistoryItem] = []
    private var saveWork: DispatchWorkItem?

    private init() {
        if let raw = try? Data(contentsOf: AppPaths.history) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            items = (try? dec.decode([HistoryItem].self, from: raw)) ?? []
        }
    }

    /// 新增或更新一条记录（同一次翻译流式完成后会多次更新同一 id）。
    func upsert(_ item: HistoryItem) {
        let settings = AppSettings.shared.data
        guard settings.historyEnabled else { return }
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
        trim(limit: settings.historyLimit)
        scheduleSave()
    }

    func toggleFavorite(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].favorite.toggle()
        scheduleSave()
    }

    func setFavorite(id: UUID, _ value: Bool) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].favorite = value
        scheduleSave()
    }

    func isFavorite(id: UUID) -> Bool { items.first { $0.id == id }?.favorite ?? false }

    func delete(ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    func clear(keepFavorites: Bool) {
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

    func saveNow() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let raw = try? enc.encode(items) {
            try? raw.write(to: AppPaths.history, options: .atomic)
        }
    }

    func exportMarkdown(_ list: [HistoryItem]) -> String {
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
