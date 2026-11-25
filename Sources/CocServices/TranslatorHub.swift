import Foundation
import CocCore

/// 基于服务类型注册表的默认翻译客户端。
public struct DefaultTranslationClient: TranslationClient {
    public static let shared = DefaultTranslationClient()

    private let providers: [ServiceType: any TranslationProvider]

    public init(providers: [ServiceType: any TranslationProvider] = Self.builtInProviders()) {
        self.providers = providers
    }

    public static func builtInProviders(session: URLSession = HTTP.session) -> [ServiceType: any TranslationProvider] {
        [
            .google: GoogleTranslator(session: session),
            .apple: AppleTranslator(),
            .deepl: DeepLTranslator(session: session),
            .openai: OpenAITranslator(session: session),
            .claude: ClaudeTranslator(session: session),
        ]
    }

    public func provider(for type: ServiceType) -> any TranslationProvider {
        if let registered = providers[type] { return registered }
        switch type {
        case .google: return GoogleTranslator()
        case .apple: return AppleTranslator()
        case .deepl: return DeepLTranslator()
        case .openai: return OpenAITranslator()
        case .claude: return ClaudeTranslator()
        }
    }

    public func stream(_ config: ServiceConfig, _ req: TranslateRequest) -> AsyncThrowingStream<TranslationEvent, Error> {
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
}

/// 翻译服务静态门面，默认转发到 `DefaultTranslationClient.shared`。
public enum TranslatorHub {
    public static func provider(for type: ServiceType) -> any TranslationProvider {
        DefaultTranslationClient.shared.provider(for: type)
    }

    public static func stream(_ config: ServiceConfig, _ req: TranslateRequest) -> AsyncThrowingStream<TranslationEvent, Error> {
        DefaultTranslationClient.shared.stream(config, req)
    }

    /// 非流式：收集完整结果（静默替换等场景使用）。
    public static func translate(_ config: ServiceConfig, _ req: TranslateRequest) async throws -> String {
        try await DefaultTranslationClient.shared.translate(config, req)
    }
}
