import Foundation
import CocCore

/// Anthropic Claude（Messages API，原生 HTTP + SSE）。
public struct ClaudeTranslator: TranslationProvider {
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

        let (bytes, response) = try await session.bytes(for: request)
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
