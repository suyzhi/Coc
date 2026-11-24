import AppKit
@preconcurrency import Vision
import CocCore

public enum OCR {
    public struct RecognizedLine: Sendable {
        public let text: String
        public let box: CGRect

        public init(text: String, box: CGRect) {
            self.text = text
            self.box = box
        }
    }

    public static func recognize(_ image: CGImage, languages: [Language], mergeParagraphs: Bool) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            let request = VNRecognizeTextRequest { req, err in
                if let err { cont.resume(throwing: err); return }
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines: [RecognizedLine] = obs.compactMap { o in
                    guard let c = o.topCandidates(1).first else { return nil }
                    return RecognizedLine(text: c.string, box: o.boundingBox)
                }
                cont.resume(returning: assemble(lines, merge: mergeParagraphs))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            let codes = languages.compactMap(\.visionCode)
            if !codes.isEmpty { request.recognitionLanguages = codes }
            DispatchQueue.global(qos: .userInitiated).async {
                do { try VNImageRequestHandler(cgImage: image).perform([request]) }
                catch { cont.resume(throwing: error) }
            }
        }
    }

    /// 按从上到下的阅读顺序拼接；可选把同一段落的行合并。
    public static func assemble(_ lines: [RecognizedLine], merge: Bool) -> String {
        guard !lines.isEmpty else { return "" }
        let sorted = lines.sorted { a, b in
            if abs(a.box.midY - b.box.midY) < min(a.box.height, b.box.height) * 0.5 { return a.box.minX < b.box.minX }
            return a.box.midY > b.box.midY
        }
        guard merge else { return sorted.map(\.text).joined(separator: "\n") }

        let avgHeight = sorted.map(\.box.height).reduce(0, +) / CGFloat(sorted.count)
        let maxRight = sorted.map(\.box.maxX).max() ?? 1
        var out = sorted[0].text
        for i in 1..<sorted.count {
            let prev = sorted[i - 1], cur = sorted[i]
            let gap = prev.box.minY - cur.box.maxY
            let sameRow = abs(prev.box.midY - cur.box.midY) < avgHeight * 0.5
            let prevEndsSentence = prev.text.range(of: #"[.!?。！？:：;；]$"#, options: .regularExpression) != nil
            let indentChanged = abs(prev.box.minX - cur.box.minX) > 0.05
            let newParagraph = gap > avgHeight * 0.8 || (prevEndsSentence && (indentChanged || prev.box.maxX < 0.8 * maxRight))
            if sameRow {
                out += "  " + cur.text
            } else if newParagraph {
                out += "\n" + cur.text
            } else if TextProcessor.isCJK(out.last) || TextProcessor.isCJK(cur.text.first) {
                out += cur.text
            } else if out.hasSuffix("-") {
                out.removeLast(); out += cur.text
            } else {
                out += " " + cur.text
            }
        }
        return out
    }
}
