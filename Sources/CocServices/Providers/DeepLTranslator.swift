import Foundation
import CocCore

/// DeepL API 翻译服务。
public struct DeepLTranslator: TranslationProvider {
    private let session: URLSession

    public init(session: URLSession = HTTP.session) {
        self.session = session
    }

    public func stream(_ req: TranslateRequest, config: ServiceConfig, emit: @Sendable (TranslationEvent) -> Void) async throws {
        emit(.full(try await Self.translate(req, config, session: session)))
    }

    public static func translate(
        _ req: TranslateRequest,
        _ config: ServiceConfig,
        session: URLSession = HTTP.session
    ) async throws -> String {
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
        let (data, response) = try await session.data(for: request)
        try await HTTP.checkStatus(response) { String(decoding: data, as: UTF8.self) }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["translations"] as? [[String: Any]] else {
            throw TranslateError("DeepL 返回格式无法解析")
        }
        return list.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }
}
