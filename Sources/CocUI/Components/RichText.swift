import SwiftUI

/// 支持 Markdown 的结果文本视图（流式输出时在末尾显示光标）。
struct RichText: View {
    let text: String
    let markdown: Bool
    let fontSize: CGFloat
    var weight: Font.Weight = .regular
    var lineSpacing: CGFloat = 3.5
    var streaming = false

    var body: some View {
        Group {
            if markdown, let attr = Self.parse(text) {
                Text(attr) + caret
            } else {
                Text(verbatim: text) + caret
            }
        }
        .font(.system(size: fontSize, weight: weight))
        .foregroundStyle(.primary)
        .lineSpacing(lineSpacing)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 流式输出时在末尾显示的光标
    private var caret: Text {
        streaming ? Text(" ▍").foregroundColor(.accentColor.opacity(0.7)) : Text("")
    }

    static func parse(_ text: String) -> AttributedString? {
        // 标题行转为加粗、列表符号统一，其他交给内联 Markdown 解析
        let pre = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let l = String(line)
            if let r = l.range(of: #"^\s{0,3}#{1,6}\s+"#, options: .regularExpression) {
                return "**" + l[r.upperBound...] + "**"
            }
            if let r = l.range(of: #"^(\s*)[-*+]\s+"#, options: .regularExpression) {
                let indent = l[r].prefix { $0 == " " }
                return indent + "• " + l[r.upperBound...]
            }
            return l
        }.joined(separator: "\n")
        return try? AttributedString(markdown: pre, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible))
    }
}
