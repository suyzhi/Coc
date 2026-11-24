import Foundation
import CocCore

public enum TranslatorHub {
    public static func provider(for type: ServiceType) -> any TranslationProvider {
        switch type {
        case .google: return GoogleTranslator()
        case .apple: return AppleTranslator()
        case .deepl: return DeepLTranslator()
        case .openai: return OpenAITranslator()
        case .claude: return ClaudeTranslator()
        }
    }

    public static func stream(_ config: ServiceConfig, _ req: TranslateRequest) -> AsyncThrowingStream<TranslationEvent, Error> {
        let provider = provider(for: config.type)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await provider.stream(req, config: config) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// 非流式：收集完整结果（静默替换等场景使用）。
    public static func translate(_ config: ServiceConfig, _ req: TranslateRequest) async throws -> String {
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
