import Foundation

public enum HTTP {
    public static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 300
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    public static func checkStatus(_ response: URLResponse, body: () async -> String) async throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let text = await body()
            throw TranslateError("HTTP \(http.statusCode)：\(extractErrorMessage(text))")
        }
    }

    public static func extractErrorMessage(_ text: String) -> String {
        if let data = text.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String { return msg }
            if let msg = obj["message"] as? String { return msg }
            if let err = obj["error"] as? String { return err }
        }
        return String(text.prefix(300))
    }

    public static func readAll(_ bytes: URLSession.AsyncBytes) async -> String {
        var data = Data()
        do { for try await b in bytes { data.append(b); if data.count > 20000 { break } } } catch {}
        return String(decoding: data, as: UTF8.self)
    }

    /// 拼接 baseURL 与路径；若用户已填写完整路径则直接使用。
    public static func endpoint(_ base: String, defaultBase: String, path: String) throws -> URL {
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
