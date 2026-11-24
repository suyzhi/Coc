import Foundation
import CocCore

public struct TranslateRequest: Sendable {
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

public enum TranslationEvent: Sendable {
    case delta(String)          // 追加正文
    case reasoning(String)      // 追加推理过程（DeepSeek-R1 等）
    case full(String)           // 一次性给出完整结果
}

public struct TranslateError: LocalizedError, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// 翻译服务提供方统一接口，新增服务只需实现此协议并在 `TranslatorHub` 注册。
public protocol TranslationProvider: Sendable {
    func stream(
        _ req: TranslateRequest,
        config: ServiceConfig,
        emit: @Sendable (TranslationEvent) -> Void
    ) async throws
}
