import Foundation
import CocCore

public struct TranslateRequest: Sendable, Equatable {
    public var text: String
    public var from: Language      // 可能为 .auto
    public var detected: Language  // 本地检测到的语言
    public var to: Language
    public var isWord: Bool

    public init(text: String, from: Language, detected: Language, to: Language, isWord: Bool) {
        self.text = text
        self.from = from
        self.detected = detected
        self.to = to
        self.isWord = isWord
    }
}

public enum TranslationEvent: Sendable, Equatable {
    case delta(String)          // 追加正文
    case reasoning(String)      // 追加推理过程（DeepSeek-R1 等）
    case full(String)           // 一次性给出完整结果
}

public struct TranslateError: LocalizedError, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// 翻译服务提供方统一接口，新增服务只需实现此协议并在 `DefaultTranslationClient` 注册。
public protocol TranslationProvider: Sendable {
    func stream(
        _ req: TranslateRequest,
        config: ServiceConfig,
        emit: @Sendable (TranslationEvent) -> Void
    ) async throws
}

/// 可注入的翻译调度客户端，便于上层模块（UI / Coordinator）与单元测试解耦。
public protocol TranslationClient: Sendable {
    func stream(_ config: ServiceConfig, _ req: TranslateRequest) -> AsyncThrowingStream<TranslationEvent, Error>
}

public extension TranslationClient {
    /// 非流式：收集完整结果（静默替换、连通性测试等场景使用）。
    func translate(_ config: ServiceConfig, _ req: TranslateRequest) async throws -> String {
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
