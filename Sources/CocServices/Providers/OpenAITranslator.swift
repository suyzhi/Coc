import Foundation
import CocCore

/// OpenAI 兼容接口（DeepSeek / OpenAI / Kimi / 通义 / OpenRouter / Ollama 等）。
public struct OpenAITranslator: TranslationProvider {
    private let session: URLSession

    public init(session: URLSession = HTTP.session) {
        self.session = session
    }

    public func stream(_ req: TranslateRequest, config: ServiceConfig, emit: @Sendable (TranslationEvent) -> Void) async throws {
        try await Self.stream(req, config, session: session, emit: emit)
    }

    public static func stream(
        _ req: TranslateRequest,
        _ config: ServiceConfig,
        session: URLSession = HTTP.session,
        emit: (TranslationEvent) -> Void
    ) async throws {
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

        let (bytes, response) = try await session.bytes(for: request)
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
