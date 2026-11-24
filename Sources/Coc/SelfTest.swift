import Foundation
import CocCore
import CocServices

/// `Coc --selftest`：不启动界面，检查文本处理、语言检测、接口地址拼接与 Google 翻译连通性。
enum SelfTest {
    static func run() async -> Int32 {
        var failed = 0
        func check(_ name: String, _ got: String, _ want: String) {
            let ok = got == want
            if !ok { failed += 1 }
            print("\(ok ? "✓" : "✗") \(name): \(got)\(ok ? "" : "  (期望 \(want))")")
        }
        check("拆分驼峰", TextProcessor.splitIdentifier("getUserName"), "get user name")
        check("拆分下划线", TextProcessor.splitIdentifier("max_retry_count"), "max retry count")
        check("普通句子不拆", TextProcessor.splitIdentifier("hello world"), "hello world")
        check("合并换行", TextProcessor.mergeLines("This is a long\nsentence that wraps.\n\nNew para-\ngraph here."),
              "This is a long sentence that wraps.\n\nNew paragraph here.")
        check("合并中文换行", TextProcessor.mergeLines("这是第一行\n第二行"), "这是第一行第二行")
        check("检测英文", LanguageDetector.detect("The quick brown fox").rawValue, "en")
        check("检测中文", LanguageDetector.detect("今天天气不错").rawValue, "zh-Hans")
        check("检测日文", LanguageDetector.detect("こんにちは、世界").rawValue, "ja")
        check("检测韩文", LanguageDetector.detect("안녕하세요").rawValue, "ko")
        check("单词判定", "\(TextProcessor.isWordLike("serendipity"))", "true")
        check("句子判定", "\(TextProcessor.isWordLike("I like apples very much."))", "false")
        let ep: (String, String) throws -> String = { base, path in try HTTP.endpoint(base, defaultBase: "https://x.com", path: path).absoluteString }
        check("地址 deepseek", (try? ep("https://api.deepseek.com", "/v1/chat/completions")) ?? "", "https://api.deepseek.com/v1/chat/completions")
        check("地址 /v1", (try? ep("https://api.openai.com/v1/", "/v1/chat/completions")) ?? "", "https://api.openai.com/v1/chat/completions")
        check("地址 智谱 v4", (try? ep("https://open.bigmodel.cn/api/paas/v4", "/v1/chat/completions")) ?? "", "https://open.bigmodel.cn/api/paas/v4/chat/completions")
        check("地址 完整", (try? ep("http://localhost:11434/v1/chat/completions", "/v1/chat/completions")) ?? "", "http://localhost:11434/v1/chat/completions")
        check("地址 claude", (try? ep("https://api.anthropic.com", "/v1/messages")) ?? "", "https://api.anthropic.com/v1/messages")
        var cfg = ServiceConfig(type: .openai, name: "t")
        cfg.userPrompt = "Translate from {from} to {to}: {text}"
        cfg.wordPrompt = "Explain {text} in {to_zh}"
        let req = TranslateRequest(text: "apple", from: .auto, detected: .en, to: .zhHans, isWord: true)
        check("提示词-单词", PromptRenderer.messages(cfg, req).user, "Explain apple in 简体中文")
        var req2 = req; req2.isWord = false
        check("提示词-句子", PromptRenderer.messages(cfg, req2).user, "Translate from English to Simplified Chinese: apple")

        var svc = ServiceConfig.makeDefault(.openai)
        svc.name = "DeepSeek · 解释 · 解释 · 解释"
        svc.applyPurpose(PromptPreset.explain)
        check("切换用途-名称", svc.name, "DeepSeek · 解释")
        check("切换用途-提示词", "\(svc.userPrompt == PromptPreset.explain.user) \(svc.manualTrigger)", "true true")
        check("匹配用途", PromptPreset.match(svc)?.id ?? "nil", "explain")
        svc.applyPurpose(PromptPreset.translate)
        check("切回翻译", "\(svc.name) \(PromptPreset.match(svc)?.id ?? "nil") \(svc.manualTrigger)", "DeepSeek translate false")
        svc.applyPurpose(PromptPreset.polish)
        svc.applyProvider(ProviderPreset.ai.first { $0.id == "kimi" }!)
        check("切换服务商", "\(svc.name) | \(svc.baseURL)", "Kimi · 润色 | https://api.moonshot.cn/v1")

        let g = TranslateRequest(text: "Hello, world! How are you?", from: .auto, detected: .en, to: .zhHans, isWord: false)
        let start = Date()
        do {
            let out = try await TranslatorHub.translate(ServiceConfig.makeDefault(.google), g)
            print("✓ Google 翻译 (\(String(format: "%.2f", Date().timeIntervalSince(start)))s): \(out)")
        } catch {
            print("! Google 翻译失败（网络问题不影响其它功能）: \(error.localizedDescription)")
        }
        if #available(macOS 26.0, *) {
            do {
                let out = try await TranslatorHub.translate(ServiceConfig.makeDefault(.apple), g)
                print("✓ Apple 翻译: \(out)")
            } catch {
                print("! Apple 翻译: \(error.localizedDescription)")
            }
        }
        if let mock = ProcessInfo.processInfo.environment["COC_MOCK_BASE"] {
            var o = ServiceConfig.makeDefault(.openai); o.baseURL = mock + "/v1"
            var c = ServiceConfig.makeDefault(.claude); c.baseURL = mock; c.apiKey = "k"
            var reasoning = ""
            var text = ""
            do {
                for try await ev in TranslatorHub.stream(o, g) {
                    if case .reasoning(let r) = ev { reasoning += r }
                    if case .delta(let d) = ev { text += d }
                }
            } catch { text = "ERR \(error)" }
            check("OpenAI 流式", text + "|" + reasoning, "你好,世界|思考")
            check("Claude 流式", (try? await TranslatorHub.translate(c, g)) ?? "ERR", "Claude说你好")
        }
        print(failed == 0 ? "全部通过" : "\(failed) 项失败")
        return failed == 0 ? 0 : 1
    }
}
