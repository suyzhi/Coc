import Foundation
import Testing
import CocCore

@Suite("CocCore 模块测试")
struct CoreTests {
    @Test("语言语族、映射代码与自动目标语言判定")
    func languageFamilyAndTargetResolution() {
        #expect(Language.zhHans.isSameFamily(as: .zhHant))
        #expect(Language.zhHant.isSameFamily(as: .zhHans))
        #expect(!Language.zhHans.isSameFamily(as: .en))

        #expect(Language.resolveTarget(for: .zhHans, primary: .zhHans, secondary: .en) == .en)
        #expect(Language.resolveTarget(for: .zhHant, primary: .zhHans, secondary: .en) == .en)
        #expect(Language.resolveTarget(for: .en, primary: .zhHans, secondary: .en) == .zhHans)
        #expect(Language.resolveTarget(for: .ja, primary: .zhHans, secondary: .en) == .zhHans)
        #expect(Language.resolveTarget(for: .en, explicitTarget: .fr, primary: .zhHans, secondary: .en) == .fr)

        #expect(Language.zhHans.googleCode == "zh-CN")
        #expect(Language.from(googleCode: "zh-CN") == .zhHans)
        #expect(Language.en.deeplTargetCode == "EN-US")
        #expect(Language.auto.deeplSourceCode == nil)
        #expect(Language.ja.visionCode == "ja-JP")
        #expect(Language.ko.speechCode == "ko-KR")
        #expect(TranslateMode.selection.shortTitle == "划词")
        #expect(AppPaths.defaultBundleIdentifier == "local.sdf2014.coc")
    }

    @Test("本地语言检测")
    func languageDetection() {
        #expect(LanguageDetector.detect("The quick brown fox") == .en)
        #expect(LanguageDetector.detect("今天天气不错") == .zhHans)
        #expect(LanguageDetector.detect("こんにちは、世界") == .ja)
        #expect(LanguageDetector.detect("안녕하세요") == .ko)
    }

    @Test("文本预处理：代码标识符拆分、换行合并、单词判定")
    func textProcessing() {
        #expect(TextProcessor.splitIdentifier("getUserName") == "get user name")
        #expect(TextProcessor.splitIdentifier("max_retry_count") == "max retry count")
        #expect(TextProcessor.splitIdentifier("kebab-case-name") == "kebab case name")
        #expect(TextProcessor.splitIdentifier("hello world") == "hello world")

        let mergedEN = TextProcessor.mergeLines("This is a long\nsentence that wraps.\n\nNew para-\ngraph here.")
        #expect(mergedEN == "This is a long sentence that wraps.\n\nNew paragraph here.")
        #expect(TextProcessor.mergeLines("这是第一行\n第二行") == "这是第一行第二行")

        #expect(TextProcessor.isWordLike("serendipity"))
        #expect(TextProcessor.isWordLike("苹果"))
        #expect(!TextProcessor.isWordLike("I like apples very much."))
        #expect(!TextProcessor.isWordLike("line1\nline2"))

        let prepared = TextProcessor.prepare("  getUserName  ", trimWhitespace: true, splitIdentifiers: true, mergeLineBreaks: false)
        #expect(prepared == "get user name")
    }

    @Test("服务配置：用途切换、服务商切换、向后兼容解码")
    func serviceConfigAndPresets() throws {
        var svc = ServiceConfig.makeDefault(.openai)
        svc.name = "DeepSeek · 解释 · 解释"
        svc.applyPurpose(PromptPreset.explain)
        #expect(svc.name == "DeepSeek · 解释")
        #expect(svc.userPrompt == PromptPreset.explain.user)
        #expect(svc.manualTrigger == true)
        #expect(PromptPreset.match(svc)?.id == "explain")

        svc.applyPurpose(PromptPreset.translate)
        #expect(svc.name == "DeepSeek")
        #expect(PromptPreset.match(svc)?.id == "translate")
        #expect(svc.manualTrigger == false)

        svc.applyPurpose(PromptPreset.polish)
        let kimi = try #require(ProviderPreset.ai.first { $0.id == "kimi" })
        svc.applyProvider(kimi)
        #expect(svc.name == "Kimi · 润色")
        #expect(svc.baseURL == "https://api.moonshot.cn/v1")

        // 缺字段 JSON 也能正常解码并填充默认值
        let minimalJSON = Data("{}".utf8)
        let decodedSettings = try JSONDecoder().decode(SettingsData.self, from: minimalJSON)
        #expect(decodedSettings.primaryLanguage == .zhHans)
        #expect(decodedSettings.secondaryLanguage == .en)
        #expect(!decodedSettings.services.isEmpty)
    }

    @Test("通用防抖 JSON 存储与设置读写往返")
    @MainActor
    func debouncedStorageAndSettingsRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coc-test-settings-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("settings.json")
        let exported = dir.appendingPathComponent("exported.json")

        let settings = AppSettings(storageURL: file)
        settings.data.fontSize = 18
        settings.data.splitCompareMode = true
        settings.saveNow()

        let reloaded = AppSettings(storageURL: file)
        #expect(reloaded.data.fontSize == 18)
        #expect(reloaded.data.splitCompareMode == true)

        try reloaded.exportSettings(to: exported)
        let imported = AppSettings(storageURL: dir.appendingPathComponent("other.json"))
        try imported.importSettings(from: exported)
        #expect(imported.data.fontSize == 18)
        #expect(imported.data.splitCompareMode == true)
    }

    @Test("历史记录存储：去重保留收藏、超限淘汰与 Markdown/JSON 导出")
    @MainActor
    func historyStoreBehavior() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("coc-test-history-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let store = HistoryStore(storageURL: tmp)
        let first = HistoryItem(source: "hello", from: .en, to: .zhHans, results: [.init(service: "Google", text: "你好")])
        store.upsert(first, enabled: true, limit: 2)
        store.setFavorite(id: first.id, true)
        #expect(store.isFavorite(id: first.id))

        // 相同原文再次插入时应去重并保留收藏状态
        let dup = HistoryItem(source: "hello", from: .en, to: .zhHans, results: [.init(service: "Google", text: "你好！")])
        store.upsert(dup, enabled: true, limit: 2)
        #expect(store.items.count == 1)
        #expect(store.items[0].favorite == true)

        // 插入更多条目超过 limit 时优先淘汰非收藏条目
        let second = HistoryItem(source: "world", from: .en, to: .zhHans, results: [.init(service: "Google", text: "世界")])
        let third = HistoryItem(source: "swift", from: .en, to: .zhHans, results: [.init(service: "Google", text: "雨燕")])
        store.upsert(second, enabled: true, limit: 2)
        store.upsert(third, enabled: true, limit: 2)
        #expect(store.items.count == 2)
        #expect(store.items.contains { $0.source == "hello" && $0.favorite })
        #expect(store.items.contains { $0.source == "swift" })

        let md = store.exportMarkdown(store.items)
        #expect(md.contains("# Coc 翻译记录"))
        #expect(md.contains("⭐️ "))
        #expect(md.contains("> hello"))

        let jsonData = try store.exportJSON(store.items)
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let decoded = try dec.decode([HistoryItem].self, from: jsonData)
        #expect(decoded.count == 2)
    }
}
