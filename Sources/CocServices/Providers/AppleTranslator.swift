import Foundation
import Translation
import CocCore

/// macOS 26+ 的系统离线翻译。需要在「系统设置 → 通用 → 语言与地区 → 翻译语言」中下载对应语言包。
public struct AppleTranslator: TranslationProvider {
    public init() {}

    public func stream(_ req: TranslateRequest, config: ServiceConfig, emit: @Sendable (TranslationEvent) -> Void) async throws {
        emit(.full(try await Self.translate(req)))
    }

    public static func translate(_ req: TranslateRequest) async throws -> String {
        guard #available(macOS 26.0, *) else {
            throw TranslateError("Apple 系统翻译需要 macOS 26 或更高版本")
        }
        let source = Locale.Language(identifier: (req.from == .auto ? req.detected : req.from).rawValue)
        let target = Locale.Language(identifier: req.to.rawValue)
        let status = await LanguageAvailability().status(from: source, to: target)
        switch status {
        case .installed:
            break
        case .supported:
            throw TranslateError("该语言对的离线语言包尚未下载：请到「系统设置 → 通用 → 语言与地区 → 翻译语言」下载")
        case .unsupported:
            throw TranslateError("Apple 翻译不支持该语言对")
        @unknown default:
            break
        }
        let session = TranslationSession(installedSource: source, target: target)
        let response = try await session.translate(req.text)
        return response.targetText
    }
}
