import Foundation

public enum SSE {
    /// 逐行读取 SSE，回调每个 data 负载。
    public static func lines(_ bytes: URLSession.AsyncBytes, onData: (String) throws -> Bool) async throws {
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            if try !onData(payload) { break }
        }
    }

    public static func json(_ s: String) -> [String: Any]? {
        guard let d = s.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
    }
}
