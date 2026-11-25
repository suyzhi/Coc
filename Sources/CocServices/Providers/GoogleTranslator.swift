import Foundation
import CocCore

/// Google 翻译（免 Key 网页接口）。
public struct GoogleTranslator: TranslationProvider {
    private let session: URLSession

    public init(session: URLSession = HTTP.session) {
        self.session = session
    }

    public func stream(_ req: TranslateRequest, config: ServiceConfig, emit: @Sendable (TranslationEvent) -> Void) async throws {
        emit(.full(try await Self.translate(req, session: session)))
    }

    public static func translate(_ req: TranslateRequest, session: URLSession = HTTP.session) async throws -> String {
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
        let (data, response) = try await session.data(for: request)
        try await HTTP.checkStatus(response) { String(decoding: data, as: UTF8.self) }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sentences = obj["sentences"] as? [[String: Any]] else {
            throw TranslateError("Google 返回格式无法解析")
        }
        return sentences.compactMap { $0["trans"] as? String }.joined()
    }
}
