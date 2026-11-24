import Foundation
import Testing
import CocCore
import CocServices

@Suite("CocServices 模块测试")
struct ServicesTests {
    @Test("HTTP 接口地址拼接")
    func endpointJoining() throws {
        func ep(_ base: String, _ path: String) throws -> String {
            try HTTP.endpoint(base, defaultBase: "https://x.com", path: path).absoluteString
        }
        #expect(try ep("https://api.deepseek.com", "/v1/chat/completions") == "https://api.deepseek.com/v1/chat/completions")
        #expect(try ep("https://api.openai.com/v1/", "/v1/chat/completions") == "https://api.openai.com/v1/chat/completions")
        #expect(try ep("https://open.bigmodel.cn/api/paas/v4", "/v1/chat/completions") == "https://open.bigmodel.cn/api/paas/v4/chat/completions")
        #expect(try ep("http://localhost:11434/v1/chat/completions", "/v1/chat/completions") == "http://localhost:11434/v1/chat/completions")
        #expect(try ep("https://api.anthropic.com", "/v1/messages") == "https://api.anthropic.com/v1/messages")
        #expect(try ep("", "/v1/messages") == "https://x.com/v1/messages")
    }

    @Test("HTTP 错误信息提取")
    func errorExtraction() {
        #expect(HTTP.extractErrorMessage(#"{"error":{"message":"invalid api key"}}"#) == "invalid api key")
        #expect(HTTP.extractErrorMessage(#"{"message":"rate limited"}"#) == "rate limited")
        #expect(HTTP.extractErrorMessage(#"{"error":"bad request"}"#) == "bad request")
        #expect(HTTP.extractErrorMessage("plain error") == "plain error")
    }

    @Test("提示词变量渲染与单词模式切换")
    func promptRendering() {
        var cfg = ServiceConfig(type: .openai, name: "t")
        cfg.systemPrompt = "From {from} to {to}"
        cfg.userPrompt = "Translate from {from} to {to}: {text}"
        cfg.wordPrompt = "Explain {text} in {to_zh}"

        let wordReq = TranslateRequest(text: "apple", from: .auto, detected: .en, to: .zhHans, isWord: true)
        let wordMsgs = PromptRenderer.messages(cfg, wordReq)
        #expect(wordMsgs.system == "From English to Simplified Chinese")
        #expect(wordMsgs.user == "Explain apple in 简体中文")

        var sentReq = wordReq
        sentReq.isWord = false
        let sentMsgs = PromptRenderer.messages(cfg, sentReq)
        #expect(sentMsgs.user == "Translate from English to Simplified Chinese: apple")

        // 无 {text} 占位符时自动附加原文
        #expect(PromptRenderer.render("请翻译为{to_zh}：", sentReq) == "请翻译为简体中文：\n\napple")
    }

    @Test("SSE JSON 解析与缺少 API Key 的前置校验")
    func sseAndValidation() async {
        let parsed = SSE.json(#"{"type":"message_stop"}"#)
        #expect(parsed?["type"] as? String == "message_stop")
        #expect(SSE.json("not-json") == nil)

        let req = TranslateRequest(text: "hello", from: .en, detected: .en, to: .zhHans, isWord: true)
        let emptyDeepL = ServiceConfig.makeDefault(.deepl)
        await #expect(throws: TranslateError.self) {
            _ = try await TranslatorHub.translate(emptyDeepL, req)
        }

        let emptyClaude = ServiceConfig.makeDefault(.claude)
        await #expect(throws: TranslateError.self) {
            _ = try await TranslatorHub.translate(emptyClaude, req)
        }
    }
}
