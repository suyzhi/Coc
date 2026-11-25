import Foundation
import Testing
import CocCore
import CocServices

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var handlers: [String: (URLRequest) throws -> (HTTPURLResponse, Data)] = [:]

    static func register(host: String, handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.lock()
        handlers[host] = handler
        lock.unlock()
    }

    static func unregister(host: String) {
        lock.lock()
        handlers.removeValue(forKey: host)
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        Self.lock.lock()
        let handler = Self.handlers[host]
        Self.lock.unlock()
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private struct MockTranslationProvider: TranslationProvider {
    let events: [TranslationEvent]

    func stream(
        _ req: TranslateRequest,
        config: ServiceConfig,
        emit: @Sendable (TranslationEvent) -> Void
    ) async throws {
        for event in events { emit(event) }
    }
}

@Suite("CocServices 模块测试")
struct ServicesTests {
    private func makeStubSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: cfg)
    }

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
        cfg.systemPrompt = "From {from} ({from_zh}) to {to} ({to_zh})"
        cfg.userPrompt = "Translate from {from} to {to}: {text}"
        cfg.wordPrompt = "Explain {text} in {to_zh}"

        let wordReq = TranslateRequest(text: "apple", from: .auto, detected: .en, to: .zhHans, isWord: true)
        let wordMsgs = PromptRenderer.messages(cfg, wordReq)
        #expect(wordMsgs.system == "From English (英语) to Simplified Chinese (简体中文)")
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

    @Test("可注入 TranslationClient 与自定义 Provider 调度")
    func defaultTranslationClientInjection() async throws {
        let client = DefaultTranslationClient(providers: [
            .openai: MockTranslationProvider(events: [
                .reasoning("先分析语境"),
                .delta("  你好，"),
                .delta("世界  "),
            ]),
        ])
        let cfg = ServiceConfig.makeDefault(.openai)
        let req = TranslateRequest(text: "Hello world", from: .en, detected: .en, to: .zhHans, isWord: false)

        let out = try await client.translate(cfg, req)
        #expect(out == "你好，世界")
    }

    @Test("OpenAI 与 Claude 流式 SSE 解析（Mock HTTP）")
    func openAIAndClaudeStreaming() async throws {
        let openAIHost = "mock-openai-\(UUID().uuidString).local"
        let claudeHost = "mock-claude-\(UUID().uuidString).local"
        defer {
            StubURLProtocol.unregister(host: openAIHost)
            StubURLProtocol.unregister(host: claudeHost)
        }

        StubURLProtocol.register(host: openAIHost) { request in
            let sse = """
            data: {"choices":[{"delta":{"reasoning_content":"思考"}}]}

            data: {"choices":[{"delta":{"content":"你好,"}}]}

            data: {"choices":[{"delta":{"content":"世界"}}]}

            data: [DONE]
            """
            let res = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(sse.utf8))
        }

        StubURLProtocol.register(host: claudeHost) { request in
            let sse = """
            data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"分析"}}

            data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Claude说你好"}}

            data: {"type":"message_stop"}
            """
            let res = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(sse.utf8))
        }

        let session = makeStubSession()
        let client = DefaultTranslationClient(providers: DefaultTranslationClient.builtInProviders(session: session))
        let req = TranslateRequest(text: "Hello", from: .en, detected: .en, to: .zhHans, isWord: true)

        var openAIConfig = ServiceConfig.makeDefault(.openai)
        openAIConfig.baseURL = "https://\(openAIHost)/v1"
        var reasoning = ""
        var text = ""
        for try await ev in client.stream(openAIConfig, req) {
            switch ev {
            case .reasoning(let r): reasoning += r
            case .delta(let d): text += d
            case .full(let f): text = f
            }
        }
        #expect(reasoning == "思考")
        #expect(text == "你好,世界")

        var claudeConfig = ServiceConfig.makeDefault(.claude)
        claudeConfig.baseURL = "https://\(claudeHost)"
        claudeConfig.apiKey = "test-key"
        let claudeText = try await client.translate(claudeConfig, req)
        #expect(claudeText == "Claude说你好")
    }
}
