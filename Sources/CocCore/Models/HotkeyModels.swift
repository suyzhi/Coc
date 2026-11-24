import Foundation
import Carbon.HIToolbox

public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    /// Carbon 修饰键掩码（cmdKey / optionKey / controlKey / shiftKey）
    public var modifiers: UInt32
    public var display: String

    public init(keyCode: UInt32, modifiers: UInt32, display: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.display = display
    }
}

public enum HotkeyAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case selection      // 划词翻译
    case input          // 输入翻译
    case screenshot     // 截图翻译
    case clipboard      // 剪贴板翻译
    case ocr            // 静默截图 OCR（识别后复制）
    case replace        // 划词替换（翻译后直接替换选中文本）

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .selection: return "划词翻译"
        case .input: return "输入翻译"
        case .screenshot: return "截图翻译"
        case .clipboard: return "剪贴板翻译"
        case .ocr: return "截图 OCR（静默复制文字）"
        case .replace: return "划词替换（静默翻译并替换）"
        }
    }

    public var detail: String {
        switch self {
        case .selection: return "选中任意文本后按下，弹出翻译窗口"
        case .input: return "打开窗口手动输入文本翻译"
        case .screenshot: return "框选屏幕区域，识别文字后翻译"
        case .clipboard: return "翻译当前剪贴板中的文本"
        case .ocr: return "框选屏幕区域，识别出的文字直接复制到剪贴板"
        case .replace: return "在可编辑区域选中文本，用第一个服务的译文替换原文"
        }
    }

    public var symbol: String {
        switch self {
        case .selection: return "character.cursor.ibeam"
        case .input: return "keyboard"
        case .screenshot: return "viewfinder"
        case .clipboard: return "doc.on.clipboard"
        case .ocr: return "text.viewfinder"
        case .replace: return "arrow.triangle.2.circlepath"
        }
    }

    public var defaultCombo: KeyCombo? {
        let opt = UInt32(optionKey)
        switch self {
        case .selection: return KeyCombo(keyCode: UInt32(kVK_ANSI_D), modifiers: opt, display: "⌥D")
        case .input: return KeyCombo(keyCode: UInt32(kVK_ANSI_A), modifiers: opt, display: "⌥A")
        case .screenshot: return KeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: opt, display: "⌥S")
        case .clipboard: return KeyCombo(keyCode: UInt32(kVK_ANSI_V), modifiers: opt, display: "⌥V")
        case .ocr: return KeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: opt | UInt32(shiftKey), display: "⌥⇧S")
        case .replace: return nil
        }
    }
}
