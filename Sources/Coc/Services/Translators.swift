import Foundation

struct TranslateRequest {
    var text: String
    var from: Language      // 可能为 .auto
    var detected: Language  // 本地检测到的语言
    var to: Language
    var isWord: Bool
}

enum TranslationEvent {
    case delta(String)          // 追加正文
    case reasoning(String)      // 追加推理过程（DeepSeek-R1 等）
    case full(String)           // 一次性给出完整结果
}

struct TranslateError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum TranslatorHub {
    static func stream(_ config: ServiceConfig, _ req: TranslateRequest) -> AsyncThrowingStream<TranslationEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    switch config.type {
                    case .google:
                        continuation.yield(.full(try await GoogleTranslator.translate(req)))
                    case .apple:
                        continuation.yield(.full(try await AppleTranslator.translate(req)))
                    case .deepl:
                        continuation.yield(.full(try await DeepLTranslator.translate(req, config)))
                    case .openai:
                        try await OpenAITranslator.stream(req, config) { continuation.yield($0) }
                    case .claude:
                        try await ClaudeTranslator.stream(req, config) { continuation.yield($0) }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// 非流式：收集完整结果（静默替换等场景使用）。
    static func translate(_ config: ServiceConfig, _ req: TranslateRequest) async throws -> String {
        var out = ""
        for try await ev in stream(config, req) {
            switch ev {
            case .delta(let s): out += s
            case .full(let s): out = s
            case .reasoning: break
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - 通用 HTTP

enum HTTP {
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 300
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    static func checkStatus(_ response: URLResponse, body: () async -> String) async throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let text = await body()
            throw TranslateError("HTTP \(http.statusCode)：\(extractErrorMessage(text))")
        }
    }

    static func extractErrorMessage(_ text: String) -> String {
        if let data = text.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String { return msg }
            if let msg = obj["message"] as? String { return msg }
            if let err = obj["error"] as? String { return err }
        }
        return String(text.prefix(300))
    }

    static func readAll(_ bytes: URLSession.AsyncBytes) async -> String {
        var data = Data()
        do { for try await b in bytes { data.append(b); if data.count > 20000 { break } } } catch {}
        return String(decoding: data, as: UTF8.self)
    }

    /// 拼接 baseURL 与路径；若用户已填写完整路径则直接使用。
    static func endpoint(_ base: String, defaultBase: String, path: String) throws -> URL {
        var b = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if b.isEmpty { b = defaultBase }
        while b.hasSuffix("/") { b.removeLast() }
        let full: String
        if b.hasSuffix(path) || b.hasSuffix("/completions") || b.hasSuffix("/messages") || b.hasSuffix("/translate") {
            full = b
        } else if path.hasPrefix("/v1/"), b.range(of: #"/v\d+(beta)?$"#, options: .regularExpression) != nil {
            // 形如 .../v1、.../api/paas/v4、.../v1beta 的地址只追加后半段路径
            full = b + String(path.dropFirst(3))
        } else {
            full = b + path
        }
        guard let url = URL(string: full) else { throw TranslateError("无效的接口地址：\(full)") }
        return url
    }
}

// MARK: - 提示词渲染

enum PromptRenderer {
    static func render(_ template: String, _ req: TranslateRequest) -> String {
        let from = req.from == .auto ? req.detected : req.from
        var out = template
            .replacingOccurrences(of: "{from}", with: from.promptName)
            .replacingOccurrences(of: "{to}", with: req.to.promptName)
            .replacingOccurrences(of: "{from_zh}", with: from.displayName)
            .replacingOccurrences(of: "{to_zh}", with: req.to.displayName)
        if out.contains("{text}") {
            out = out.replacingOccurrences(of: "{text}", with: req.text)
        } else {
            out += "\n\n" + req.text
        }
        return out
    }

    static func messages(_ config: ServiceConfig, _ req: TranslateRequest) -> (system: String, user: String) {
        let template: String
        if req.isWord, !config.wordPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            template = config.wordPrompt
        } else if !config.userPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            template = config.userPrompt
        } else {
            template = PromptPreset.translate.user
        }
        let system = config.systemPrompt
            .replacingOccurrences(of: "{from}", with: (req.from == .auto ? req.detected : req.from).promptName)
            .replacingOccurrences(of: "{to}", with: req.to.promptName)
        return (system, render(template, req))
    }
}

// MARK: - Google（免 Key 网页接口）

enum GoogleTranslator {
    static func translate(_ req: TranslateRequest) async throws -> String {
        var comps = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        comps.queryItems = [
            .init(name: "client", value: "gtx"),
            .init(name: "sl", value: req.from.googleCode),
            .init(name: "tl", value: req.to.googleCode),
            .init(name: "dt", value: "t"),
            .init(name: "dj", value: "1"),
        ]
        var request = URLRequest(url: comps.url!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let q = req.text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        request.httpBody = "q=\(q)".data(using: .utf8)
        request.timeoutInterval = 15
        let (data, response) = try await HTTP.session.data(for: request)
        try await HTTP.checkStatus(response) { String(decoding: data, as: UTF8.self) }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sentences = obj["sentences"] as? [[String: Any]] else {
            throw TranslateError("Google 返回格式无法解析")
        }
        return sentences.compactMap { $0["trans"] as? String }.joined()
    }
}

// MARK: - DeepL

enum DeepLTranslator {
    static func translate(_ req: TranslateRequest, _ config: ServiceConfig) async throws -> String {
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw TranslateError("请先在设置中填写 DeepL API Key") }
        let defaultBase = key.hasSuffix(":fx") ? "https://api-free.deepl.com" : "https://api.deepl.com"
        let url = try HTTP.endpoint(config.baseURL, defaultBase: defaultBase, path: "/v2/translate")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("DeepL-Auth-Key \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["text": [req.text], "target_lang": req.to.deeplTargetCode]
        if let src = req.from.deeplSourceCode { body["source_lang"] = src }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 20
        let (data, response) = try await HTTP.session.data(for: request)
        try await HTTP.checkStatus(response) { String(decoding: data, as: UTF8.self) }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["translations"] as? [[String: Any]] else {
            throw TranslateError("DeepL 返回格式无法解析")
        }
        return list.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }
}

// MARK: - SSE 解析

enum SSE {
    /// 逐行读取 SSE，回调每个 data 负载。
    static func lines(_ bytes: URLSession.AsyncBytes, onData: (String) throws -> Bool) async throws {
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            if try !onData(payload) { break }
        }
    }

    static func json(_ s: String) -> [String: Any]? {
        guard let d = s.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
    }
}

// MARK: - OpenAI 兼容（DeepSeek / OpenAI / Kimi / 通义 / OpenRouter / Ollama ...）

enum OpenAITranslator {
    static func stream(_ req: TranslateRequest, _ config: ServiceConfig, emit: (TranslationEvent) -> Void) async throws {
        let url = try HTTP.endpoint(config.baseURL, defaultBase: "https://api.openai.com", path: "/v1/chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }

        let (system, user) = PromptRenderer.messages(config, req)
        var messages: [[String: Any]] = []
        if !system.isEmpty { messages.append(["role": "system", "content": system]) }
        messages.append(["role": "user", "content": user])
        var body: [String: Any] = [
            "model": config.model.isEmpty ? "gpt-4o-mini" : config.model,
            "messages": messages,
            "stream": true,
        ]
        if config.sendTemperature { body["temperature"] = config.temperature }
        if config.maxTokens > 0 { body["max_tokens"] = config.maxTokens }
        if let extra = SSE.json(config.extraBody) { body.merge(extra) { _, new in new } }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await HTTP.session.bytes(for: request)
        try await HTTP.checkStatus(response) { await HTTP.readAll(bytes) }
        var got = false
        try await SSE.lines(bytes) { payload in
            guard let obj = SSE.json(payload) else { return true }
            if let err = obj["error"] as? [String: Any] {
                throw TranslateError((err["message"] as? String) ?? "接口返回错误")
            }
            guard let choice = (obj["choices"] as? [[String: Any]])?.first else { return true }
            let delta = (choice["delta"] as? [String: Any]) ?? (choice["message"] as? [String: Any]) ?? [:]
            if let r = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String), !r.isEmpty {
                emit(.reasoning(r))
            }
            if let c = delta["content"] as? String, !c.isEmpty {
                got = true
                emit(.delta(c))
            }
            return true
        }
        if !got { throw TranslateError("模型没有返回内容") }
    }
}

// MARK: - Anthropic Claude（Messages API，原生 HTTP + SSE）

enum ClaudeTranslator {
    static func stream(_ req: TranslateRequest, _ config: ServiceConfig, emit: (TranslationEvent) -> Void) async throws {
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw TranslateError("请先在设置中填写 Anthropic API Key") }
        let url = try HTTP.endpoint(config.baseURL, defaultBase: "https://api.anthropic.com", path: "/v1/messages")
        let model = config.model.isEmpty ? "claude-opus-5" : config.model
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let (system, user) = PromptRenderer.messages(config, req)
        var body: [String: Any] = [
            "model": model,
            "max_tokens": config.maxTokens > 0 ? config.maxTokens : 4096,
            "stream": true,
            "messages": [["role": "user", "content": user]],
        ]
        if !system.isEmpty { body["system"] = system }
        // 新一代模型不再接受 temperature；仅在用户显式开启时发送
        if config.sendTemperature { body["temperature"] = config.temperature }
        // 翻译属于低延迟场景：官方接口上的 Opus 5 / Fable 系列使用 low effort，
        // 并开启服务端拒答回退（fallbacks: "default"）
        let official = url.host?.hasSuffix("anthropic.com") ?? false
        if official, model.hasPrefix("claude-opus-5") || model.hasPrefix("claude-fable") || model.hasPrefix("claude-sonnet-5") {
            body["output_config"] = ["effort": "low"]
        }
        if official, model == "claude-opus-5" || model.hasPrefix("claude-fable-5-1") {
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        if let extra = SSE.json(config.extraBody) { body.merge(extra) { _, new in new } }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await HTTP.session.bytes(for: request)
        try await HTTP.checkStatus(response) { await HTTP.readAll(bytes) }
        var got = false
        try await SSE.lines(bytes) { payload in
            guard let obj = SSE.json(payload), let type = obj["type"] as? String else { return true }
            switch type {
            case "content_block_delta":
                if let delta = obj["delta"] as? [String: Any] {
                    if delta["type"] as? String == "text_delta", let t = delta["text"] as? String {
                        got = true
                        emit(.delta(t))
                    } else if delta["type"] as? String == "thinking_delta", let t = delta["thinking"] as? String, !t.isEmpty {
                        emit(.reasoning(t))
                    }
                }
            case "message_delta":
                if let delta = obj["delta"] as? [String: Any], delta["stop_reason"] as? String == "refusal" {
                    throw TranslateError("模型拒绝了该请求（refusal）")
                }
            case "error":
                let msg = ((obj["error"] as? [String: Any])?["message"] as? String) ?? "接口返回错误"
                throw TranslateError(msg)
            case "message_stop":
                return false
            default:
                break
            }
            return true
        }
        if !got { throw TranslateError("模型没有返回内容") }
    }
}
