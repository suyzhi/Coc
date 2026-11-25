import AppKit
import CocCore
import CocSystem

/// 翻译面板内支持的本地快捷键命令。
public enum TranslatePanelCommand: Equatable, Sendable {
    case escape
    case selectAdjacentService(Int)
    case redo
    case copyActiveResult
    case editAction(String) // c, v, x, a, z
    case close
    case togglePin
    case retryAll
    case toggleFavorite
    case clearInput
    case focusInput
    case toggleSplitCompare
    case openSettings
    case openHistory
    case copyResult(Int)
}

/// 翻译面板本地按键解析与分发器。
public enum TranslateKeyRouter {
    public static let escapeKeyCode: UInt16 = 53
    public static let tabKeyCode: UInt16 = 48

    public static func resolve(
        keyCode: UInt16,
        key: String,
        modifiers rawModifiers: NSEvent.ModifierFlags
    ) -> TranslatePanelCommand? {
        let mods = rawModifiers.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        let lower = key.lowercased()

        if keyCode == escapeKeyCode && mods.isEmpty {
            return .escape
        }
        if keyCode == tabKeyCode && mods == .control {
            return .selectAdjacentService(1)
        }
        if keyCode == tabKeyCode && mods == [.control, .shift] {
            return .selectAdjacentService(-1)
        }
        if mods == [.command, .shift], lower == "z" {
            return .redo
        }
        if mods == [.command, .shift], lower == "c" {
            return .copyActiveResult
        }
        guard mods == .command else { return nil }
        if ["c", "v", "x", "a", "z"].contains(lower) {
            return .editAction(lower)
        }
        switch lower {
        case "w": return .close
        case "p": return .togglePin
        case "r": return .retryAll
        case "s": return .toggleFavorite
        case "k": return .clearInput
        case "l": return .focusInput
        case "[": return .selectAdjacentService(-1)
        case "]": return .selectAdjacentService(1)
        case "\\": return .toggleSplitCompare
        case ",": return .openSettings
        case "y": return .openHistory
        case "1", "2", "3", "4", "5", "6", "7", "8", "9":
            return .copyResult(Int(lower)! - 1)
        default:
            return nil
        }
    }

    @MainActor
    static func handle(
        _ event: NSEvent,
        panel: NSPanel,
        vm: TranslationViewModel,
        onClose: () -> Void,
        onOpenSettings: () -> Void,
        onOpenHistory: () -> Void
    ) -> Bool {
        let key = event.charactersIgnoringModifiers ?? ""
        guard let command = resolve(keyCode: event.keyCode, key: key, modifiers: event.modifierFlags) else {
            return false
        }
        switch command {
        case .escape:
            if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
            if Speaker.shared.speakingID != nil { Speaker.shared.stop(); return true }
            onClose()
            return true
        case .selectAdjacentService(let delta):
            vm.selectAdjacentService(delta: delta)
            return true
        case .redo:
            return NSApp.sendAction(Selector(("redo:")), to: nil, from: panel)
        case .copyActiveResult:
            vm.copyActiveResult()
            return true
        case .editAction(let letter):
            let selectors: [String: Selector] = [
                "c": #selector(NSText.copy(_:)),
                "v": #selector(NSText.paste(_:)),
                "x": #selector(NSText.cut(_:)),
                "a": #selector(NSText.selectAll(_:)),
                "z": Selector(("undo:")),
            ]
            guard let sel = selectors[letter] else { return false }
            // 面板不激活应用时，编辑类快捷键直接发给第一响应者，不依赖主菜单
            return NSApp.sendAction(sel, to: nil, from: panel)
        case .close:
            onClose()
        case .togglePin:
            vm.pinned.toggle()
        case .retryAll:
            vm.retryAll()
        case .toggleFavorite:
            vm.toggleFavorite()
        case .clearInput:
            vm.clearInput()
        case .focusInput:
            vm.focusSelectAll = true
            vm.focusToken += 1
        case .toggleSplitCompare:
            AppSettings.shared.data.splitCompareMode.toggle()
        case .openSettings:
            onOpenSettings()
        case .openHistory:
            onOpenHistory()
        case .copyResult(let index):
            vm.copyResult(at: index)
        }
        return true
    }
}
