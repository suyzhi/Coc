import AppKit
import Combine
import CocCore
import CocServices
import CocSystem

/// 翻译主面板的显隐阶段（进场 3D 书页抬起，退场居中模糊缓缓缩小消散）。
public enum PresentationPhase: Equatable, Sendable {
    /// 进场前预备态：3D 书页平放于桌面并失焦（无动画直置首帧）
    case preparingEntry
    /// 正常展示态：正面清晰呈现
    case presented
    /// 退场消散态：居中缓缓缩小、光学模糊并淡出
    case dismissing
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
    @Published public var busy = false                                      // OCR 等前置步骤进行中
    @Published public var presentationPhase: PresentationPhase = .preparingEntry
    @Published public var focusToken = 0
    public var focusSelectAll = true
    @Published public var contentHeight: CGFloat = 200

    public var presented: Bool { presentationPhase == .presented }

    public private(set) var lastRequest: TranslateRequest?
    private var historyID: UUID?
    private var autoCopied = false
    private var cancellables: Set<AnyCancellable> = []

    private let settingsStore: AppSettings
    private let historyStore: HistoryStore
    private let translator: any TranslationClient
    private let copyToClipboard: @MainActor (String) -> Void
    private let showToast: @MainActor (String, String) -> Void

    public init(
        settingsStore: AppSettings? = nil,
        historyStore: HistoryStore? = nil,
        translator: any TranslationClient = DefaultTranslationClient.shared,
        copyToClipboard: @escaping @MainActor (String) -> Void = { Clipboard.copy($0) },
        showToast: @escaping @MainActor (String, String) -> Void = { Toast.show($0, symbol: $1) }
    ) {
        let resolvedSettings = settingsStore ?? .shared
        let resolvedHistory = historyStore ?? .shared
        self.settingsStore = resolvedSettings
        self.historyStore = resolvedHistory
        self.translator = translator
        self.copyToClipboard = copyToClipboard
        self.showToast = showToast

        rebuildServices()
        resolvedSettings.$data
            .map(\.services)
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.rebuildServices() }
            }
            .store(in: &cancellables)
    }

    public var settings: SettingsData { settingsStore.data }

    /// 服务配置变化时重建结果卡片（保留已有结果）。
    public func rebuildServices() {
        let enabled = settingsStore.enabledServices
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
        let client = translator
        r.task = Task { [weak self, weak r] in
            guard let r else { return }
            do {
                for try await ev in client.stream(r.config, req) {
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

    public func cancelAll() {
        for r in results { r.task?.cancel(); r.loading = false }
    }

    private func serviceFinished(_ r: ServiceResult) {
        if settings.autoCopyFirstResult, !autoCopied, r.error == nil, !r.text.isEmpty {
            // 只复制排在最前面、且已完成的服务结果
            if let first = results.first(where: { $0.started }), first === r {
                autoCopied = true
                copyToClipboard(r.text)
            }
        }
        saveHistory()
    }

    private func saveHistory() {
        guard let req = lastRequest, let id = historyID, mode != .history else { return }
        let done = results.filter { $0.started && $0.error == nil && !$0.text.isEmpty }
        guard !done.isEmpty else { return }
        let item = HistoryItem(
            id: id,
            source: req.text,
            from: req.from == .auto ? req.detected : req.from,
            to: req.to,
            results: done.map { .init(service: $0.config.name, text: $0.text) },
            favorite: favorite,
            mode: mode.rawValue
        )
        historyStore.upsert(item, enabled: settings.historyEnabled, limit: settings.historyLimit)
    }

    public func toggleFavorite() {
        guard let id = historyID else {
            showToast("还没有可收藏的翻译结果", "exclamationmark.circle")
            return
        }
        if !historyStore.items.contains(where: { $0.id == id }) { saveHistory() }
        favorite.toggle()
        historyStore.setFavorite(id: id, favorite)
        showToast(favorite ? "已收藏" : "已取消收藏", favorite ? "star.fill" : "star.slash")
    }

    public func copyResult(at index: Int) {
        if index >= 0 && index < results.count && !results[index].text.isEmpty {
            copyToClipboard(results[index].text)
            showToast("已复制「\(results[index].config.name)」的结果", "checkmark.circle.fill")
            return
        }
        let list = results.filter { !$0.text.isEmpty }
        guard index >= 0 && index < list.count else { return }
        copyToClipboard(list[index].text)
        showToast("已复制「\(list[index].config.name)」的结果", "checkmark.circle.fill")
    }

    public func copyActiveResult() {
        guard let active = activeResult, !active.text.isEmpty else { return }
        copyToClipboard(active.text)
        showToast("已复制「\(active.config.name)」的结果", "checkmark.circle.fill")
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
