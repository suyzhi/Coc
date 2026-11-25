import Foundation

public enum TranslateMode: String, Sendable {
    case selection, input, screenshot, clipboard, history

    public var title: String {
        switch self {
        case .selection: return "划词翻译"
        case .input: return "输入翻译"
        case .screenshot: return "截图翻译"
        case .clipboard: return "剪贴板翻译"
        case .history: return "历史记录"
        }
    }

    public var shortTitle: String {
        switch self {
        case .selection: return "划词"
        case .input: return "Coc"
        case .screenshot: return "截图"
        case .clipboard: return "剪贴板"
        case .history: return "历史"
        }
    }

    public var symbol: String {
        switch self {
        case .selection: return "character.cursor.ibeam"
        case .input: return "keyboard"
        case .screenshot: return "viewfinder"
        case .clipboard: return "doc.on.clipboard"
        case .history: return "clock.arrow.circlepath"
        }
    }
}
