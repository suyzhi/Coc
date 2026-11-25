import AppKit
import Combine
import CocCore
import CocServices
import CocSystem

@MainActor
public final class ServiceResult: ObservableObject, Identifiable {
    public nonisolated let config: ServiceConfig
    public nonisolated var id: UUID { config.id }
    @Published public var text = ""
    @Published public var reasoning = ""
    @Published public var error: String?
    @Published public var loading = false
    @Published public var collapsed: Bool
    @Published public var started = false
    var task: Task<Void, Never>?

    public init(config: ServiceConfig) {
        self.config = config
        self.collapsed = config.manualTrigger
    }

    public func reset() {
        task?.cancel()
        task = nil
        text = ""
        reasoning = ""
        error = nil
        loading = false
        started = false
    }
}

@MainActor
public final class TranslationViewModel: ObservableObject {
    @Published public var input = ""
    @Published public var sourceLang: Language = .auto
    @Published public var targetLang: Language = .auto
    @Published public var detected: Language?
    @Published public var results: [ServiceResult] = []
    @Published public var selectedServiceID: UUID?
    @Published public var pinned = false
    @Published public var favorite = false
    @Published public var mode: TranslateMode = .input
    @Published public var hint: String?
    @Published public var busy = false          // OCR 等前置步骤进行中
    @Published public var presented = false     // 控制 3D 书页抬起/放回与模糊淡入淡出
    @Published public var focusToken = 0
    public var focusSelectAll = true
    @Published public var contentHeight: CGFloat = 200

    public private(set) var lastRequest: TranslateRequest?
    private var historyID: UUID?
    private var autoCopied = false
    private var cancellables: Set<AnyCancellable> = []

    public init() {
        rebuildServices()
        AppSettings.shared.$data
            .map(\.services)
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.rebuildServices() }
            }
            .store(in: &cancellables)
    }

    public var settings: SettingsData { AppSettings.shared.data }

    /// 服务配置变化时重建结果卡片（保留已有结果）。
    public func rebuildServices() {
        let enabled = AppSettings.shared.enabledServices
        let old = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })
        results = enabled.map { cfg in
            if let r = old[cfg.id], r.config == cfg { return r }
            old[cfg.id]?.task?.cancel()
            return ServiceResult(config: cfg)
        }
        ensureValidSelection()
    }

    public var activeResult: ServiceResult? {
        if let id = selectedServiceID, let match = results.first(where: { $0.id == id }) {
            return match
        }
        return results.first
    }

    public var activeResultIndex: Int? {
        guard let active = activeResult else { return nil }
        return results.firstIndex { $0.id == active.id }
    }

    private func ensureValidSelection(preferAuto: Bool = false) {
        if !preferAuto, let id = selectedServiceID, results.contains(where: { $0.id == id }) {
            return
        }
        selectedServiceID = (results.first(where: { !$0.config.manualTrigger }) ?? results.first)?.id
    }

    public func selectService(_ r: ServiceResult) {
        selectedServiceID = r.id
        if !r.started && lastRequest != nil {
            run(r)
        }
    }

    public func selectAdjacentService(delta: Int) {
        guard !results.isEmpty else { return }
        let current = activeResultIndex ?? 0
        let next = (current + delta + results.count) % results.count
        selectService(results[next])
    }

    // MARK: - 语言

    public var effectiveSource: Language { sourceLang == .auto ? (detected ?? .auto) : sourceLang }

    public func resolvedTarget(for detected: Language) -> Language {
        Language.resolveTarget(
            for: detected,
            explicitTarget: targetLang,
            primary: settings.primaryLanguage,
            secondary: settings.secondaryLanguage
        )
    }

    public var currentTarget: Language {
        resolvedTarget(for: sourceLang == .auto ? (detected ?? LanguageDetector.detect(input)) : sourceLang)
    }

    public func swapLanguages() {
        let src = effectiveSource == .auto ? LanguageDetector.detect(input) : effectiveSource
        let tgt = currentTarget
        sourceLang = tgt
        targetLang = src
        translate()
    }

    // MARK: - 翻译

    public func load(text: String, mode: TranslateMode, translateNow: Bool = true) {
        cancelAll()
        self.mode = mode
        input = text
        hint = nil
        detected = nil
        historyID = nil
        favorite = false
        for r in results { r.reset(); r.collapsed = r.config.manualTrigger }
        ensureValidSelection(preferAuto: true)
        if translateNow && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translate()
        }
    }

    public func translate() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        cancelAll()
        guard !text.isEmpty else { return }
        hint = nil
        let det = LanguageDetector.detect(text)
        detected = det
        let from = sourceLang
        let to = resolvedTarget(for: from == .auto ? det : from)
        let req = TranslateRequest(text: text, from: from, detected: det, to: to, isWord: TextProcessor.isWordLike(text))
        lastRequest = req
        autoCopied = false
        historyID = UUID()
        favorite = false
        ensureValidSelection()
        for r in results {
            r.reset()
            let shouldRun = !r.config.manualTrigger || r.id == selectedServiceID || (settings.splitCompareMode && !r.collapsed)
            if shouldRun { run(r, req) }
        }
    }

    public func run(_ r: ServiceResult, _ req: TranslateRequest? = nil) {
        guard let req = req ?? lastRequest else { return }
        r.reset()
        r.started = true
        r.loading = true
        r.collapsed = false
        r.task = Task { [weak self, weak r] in
            guard let r else { return }
            do {
                for try await ev in TranslatorHub.stream(r.config, req) {
                    if Task.isCancelled { return }
                    switch ev {
                    case .delta(let s): r.text += s
                    case .full(let s): r.text = s
                    case .reasoning(let s): r.reasoning += s
                    }
                }
                if Task.isCancelled { return }
                r.text = r.text.trimmingCharacters(in: .whitespacesAndNewlines)
                r.loading = false
                self?.serviceFinished(r)
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                if let urlErr = error as? URLError, urlErr.code == .cancelled { return }
                r.loading = false
                r.error = error.localizedDescription
                self?.serviceFinished(r)
            }
        }
    }

    public func retryAll() {
        guard lastRequest != nil else { translate(); return }
        for r in results where r.started || !r.config.manualTrigger { run(r) }
    }

    public func toggleCollapse(_ r: ServiceResult) {
        if r.collapsed && !r.started && lastRequest != nil {
            run(r)
        } else {
            r.collapsed.toggle()
        }
    }

    public func cancelAll() {
        for r in results { r.task?.cancel(); r.loading = false }
    }

    private func serviceFinished(_ r: ServiceResult) {
        if settings.autoCopyFirstResult, !autoCopied, r.error == nil, !r.text.isEmpty {
            // 只复制排在最前面、且已完成的服务结果
            if let first = results.first(where: { $0.started }), first === r {
                autoCopied = true
                Clipboard.copy(r.text)
            }
        }
        saveHistory()
    }

    private func saveHistory() {
        guard let req = lastRequest, let id = historyID, mode != .history else { return }
        let done = results.filter { $0.started && $0.error == nil && !$0.text.isEmpty }
        guard !done.isEmpty else { return }
        let item = HistoryItem(id: id, source: req.text, from: req.from == .auto ? req.detected : req.from, to: req.to,
                               results: done.map { .init(service: $0.config.name, text: $0.text) },
                               favorite: favorite, mode: mode.rawValue)
        HistoryStore.shared.upsert(item)
    }

    public func toggleFavorite() {
        guard let id = historyID else {
            Toast.show("还没有可收藏的翻译结果", symbol: "exclamationmark.circle")
            return
        }
        if !HistoryStore.shared.items.contains(where: { $0.id == id }) { saveHistory() }
        favorite.toggle()
        HistoryStore.shared.setFavorite(id: id, favorite)
        Toast.show(favorite ? "已收藏" : "已取消收藏", symbol: favorite ? "star.fill" : "star.slash")
    }

    public func copyResult(at index: Int) {
        if index >= 0 && index < results.count && !results[index].text.isEmpty {
            Clipboard.copy(results[index].text)
            Toast.show("已复制「\(results[index].config.name)」的结果")
            return
        }
        let list = results.filter { !$0.text.isEmpty }
        guard index >= 0 && index < list.count else { return }
        Clipboard.copy(list[index].text)
        Toast.show("已复制「\(list[index].config.name)」的结果")
    }

    public func copyActiveResult() {
        guard let active = activeResult, !active.text.isEmpty else { return }
        Clipboard.copy(active.text)
        Toast.show("已复制「\(active.config.name)」的结果")
    }

    public func clearInput() {
        cancelAll()
        input = ""
        detected = nil
        lastRequest = nil
        for r in results { r.reset(); r.collapsed = r.config.manualTrigger }
        focusSelectAll = true
        focusToken += 1
    }
}
