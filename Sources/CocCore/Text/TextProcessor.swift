import Foundation

public enum TextProcessor {
    /// 按指定选项对原文做预处理（纯函数，便于测试）。
    public static func prepare(
        _ raw: String,
        trimWhitespace: Bool,
        splitIdentifiers: Bool,
        mergeLineBreaks: Bool
    ) -> String {
        var text = raw
        if trimWhitespace { text = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if splitIdentifiers { text = splitIdentifier(text) }
        if mergeLineBreaks { text = mergeLines(text) }
        return text
    }

    /// 按给定的设置数据对原文做预处理。
    public static func prepare(_ raw: String, using settings: SettingsData) -> String {
        prepare(
            raw,
            trimWhitespace: settings.trimWhitespace,
            splitIdentifiers: settings.splitIdentifiers,
            mergeLineBreaks: settings.mergeLineBreaks
        )
    }

    /// 按当前应用设置对原文做预处理。
    @MainActor
    public static func prepare(_ raw: String) -> String {
        prepare(raw, using: AppSettings.shared.data)
    }

    /// 单个代码标识符（camelCase / snake_case / kebab-case）拆成单词，便于翻译。
    public static func splitIdentifier(_ text: String) -> String {
        guard !text.isEmpty, text.count <= 80,
              text.range(of: #"^[A-Za-z][A-Za-z0-9]*([_\-][A-Za-z0-9]+)+$|^[a-z]+([A-Z][a-z0-9]*)+$|^[A-Z][a-z0-9]+([A-Z][a-z0-9]*)+$"#,
                         options: .regularExpression) != nil else { return text }
        var out = text.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        out = out.replacingOccurrences(of: #"([a-z0-9])([A-Z])"#, with: "$1 $2", options: .regularExpression)
        out = out.replacingOccurrences(of: #"([A-Z]+)([A-Z][a-z])"#, with: "$1 $2", options: .regularExpression)
        return out.lowercased()
    }

    /// 合并段落内的硬换行（PDF 复制的文本常见），保留空行分段。
    public static func mergeLines(_ text: String) -> String {
        let paragraphs = text.splitByRegex(#"\n\s*\n"#)
        return paragraphs.map { para -> String in
            let lines = para.split(separator: "\n", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
            var out = ""
            for line in lines {
                if out.isEmpty { out = line; continue }
                if out.hasSuffix("-"), let f = line.first, f.isLowercase {
                    out.removeLast(); out += line          // 连字符断词
                } else if isCJK(out.last) || isCJK(line.first) {
                    out += line
                } else {
                    out += " " + line
                }
            }
            return out
        }.joined(separator: "\n\n")
    }

    public static func isCJK(_ c: Character?) -> Bool {
        guard let v = c?.unicodeScalars.first?.value else { return false }
        return (0x3000...0x9FFF).contains(v) || (0xAC00...0xD7AF).contains(v) || (0xFF00...0xFFEF).contains(v)
    }

    /// 判断是否为单词或短语（用于切换“词典”提示词）。
    public static func isWordLike(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains("\n") else { return false }
        if t.unicodeScalars.contains(where: { isCJK(Character($0)) }) {
            return t.count <= 4
        }
        let words = t.split(whereSeparator: { $0 == " " })
        return words.count <= 3 && t.count <= 40 && t.range(of: #"[.!?。！？]$"#, options: .regularExpression) == nil
    }
}

public extension String {
    func splitByRegex(_ pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [self] }
        var parts: [String] = []
        var last = startIndex
        for m in re.matches(in: self, range: NSRange(startIndex..., in: self)) {
            guard let r = Range(m.range, in: self) else { continue }
            parts.append(String(self[last..<r.lowerBound]))
            last = r.upperBound
        }
        parts.append(String(self[last...]))
        return parts
    }
}
