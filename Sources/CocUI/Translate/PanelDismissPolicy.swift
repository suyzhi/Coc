import AppKit
import CoreGraphics

/// 窗口快照描述，用于纯逻辑判断某窗口是否为可交互的弹出菜单。
public struct PopupWindowDescriptor: Equatable, Sendable {
    public let isSameAsPanel: Bool
    public let isVisible: Bool
    public let level: Int
    public let ignoresMouseEvents: Bool
    public let className: String

    public init(
        isSameAsPanel: Bool,
        isVisible: Bool,
        level: Int,
        ignoresMouseEvents: Bool,
        className: String
    ) {
        self.isSameAsPanel = isSameAsPanel
        self.isVisible = isVisible
        self.level = level
        self.ignoresMouseEvents = ignoresMouseEvents
        self.className = className
    }

    @MainActor
    public init(window: NSWindow, panel: NSWindow) {
        self.init(
            isSameAsPanel: window === panel,
            isVisible: window.isVisible,
            level: window.level.rawValue,
            ignoresMouseEvents: window.ignoresMouseEvents,
            className: NSStringFromClass(type(of: window))
        )
    }
}

/// 翻译浮窗收到 `resignKey()` 时的处理决策。
public enum ResignKeyAction: Equatable, Sendable {
    /// 允许 AppKit 执行默认 `super.resignKey()`（不自动关闭）。
    case passThrough
    /// 抑制 `super.resignKey()` 并保持打开（关闭动画期间或弹出菜单展开期间）。
    case suppressOnly
    /// 抑制 `super.resignKey()`（防止液态玻璃闪白）并立即关闭。
    case suppressAndCloseImmediately
    /// 抑制 `super.resignKey()` 并延迟确认（光标在卡片内，可能是正在弹出菜单）。
    case suppressAndDeferCheck
}

/// 收到外部进程全局鼠标点击时的处理决策。
public enum OutsideClickAction: Equatable, Sendable {
    case ignore
    case closeImmediately
    case deferUntilMenuEnds
}

/// 弹出菜单结束跟踪后的处理决策。
public enum PostMenuAction: Equatable, Sendable {
    case ignore
    case close
    case restorePanelKey
}

/// 翻译浮窗自动关闭与焦点同步的纯决策策略（便于单元测试覆盖所有失焦边界场景）。
public enum PanelDismissPolicy {
    public static let popUpMenuLevel = Int(CGWindowLevelForKey(.popUpMenuWindow))
    public static let helpWindowLevel = Int(CGWindowLevelForKey(.helpWindow))

    /// 仅将真正的可交互弹出菜单窗口视为弹窗；
    /// 明确排除 Tooltip / HelpTag（`kCGHelpWindowLevel = 200` 且 `ignoresMouseEvents = true`）、
    /// Toast 提示条与拖拽层，防止悬停出现提示框后点击其他应用无法关闭浮窗。
    public static func isPopupMenuWindow(_ window: PopupWindowDescriptor) -> Bool {
        guard !window.isSameAsPanel, window.isVisible, !window.ignoresMouseEvents else {
            return false
        }
        let lower = window.className.lowercased()
        if lower.contains("tooltip") || lower.contains("helptag") {
            return false
        }
        return window.level >= popUpMenuLevel && window.level < helpWindowLevel
    }

    public static func shouldAutoClose(
        isVisible: Bool,
        closing: Bool,
        closeOnDeactivate: Bool,
        isPinned: Bool
    ) -> Bool {
        isVisible && !closing && closeOnDeactivate && !isPinned
    }

    public static func resignKeyAction(
        isSynchronizingKeyState: Bool,
        closing: Bool,
        isVisible: Bool,
        closeOnDeactivate: Bool,
        isPinned: Bool,
        hasOpenPopupMenu: Bool,
        otherAppWindowIsKey: Bool,
        mouseInVisibleCard: Bool
    ) -> ResignKeyAction {
        if isSynchronizingKeyState { return .passThrough }
        if closing { return .suppressOnly }
        guard isVisible else { return .passThrough }
        if hasOpenPopupMenu { return .suppressOnly }
        guard closeOnDeactivate, !isPinned else { return .passThrough }
        if otherAppWindowIsKey || !mouseInVisibleCard {
            return .suppressAndCloseImmediately
        }
        return .suppressAndDeferCheck
    }

    public static func globalMouseDownAction(
        isVisible: Bool,
        closing: Bool,
        closeOnDeactivate: Bool,
        isPinned: Bool,
        hasMarkedText: Bool,
        hasOpenPopupMenu: Bool,
        clickInsidePopupMenu: Bool
    ) -> OutsideClickAction {
        guard shouldAutoClose(
            isVisible: isVisible,
            closing: closing,
            closeOnDeactivate: closeOnDeactivate,
            isPinned: isPinned
        ) else {
            return .ignore
        }
        // 正在输入法组词时，点击候选栏来自外部输入法进程，不由此处直接关闭；
        // 若实际点击了其他应用窗口，面板会收到 resignKey 或应用切换通知并关闭。
        if hasMarkedText {
            return .ignore
        }
        if hasOpenPopupMenu {
            return clickInsidePopupMenu ? .ignore : .deferUntilMenuEnds
        }
        return .closeImmediately
    }

    public static func shouldCloseOnAppActivation(
        activatedPID: pid_t,
        ownPID: pid_t,
        isVisible: Bool,
        closing: Bool,
        closeOnDeactivate: Bool,
        isPinned: Bool
    ) -> Bool {
        guard activatedPID != ownPID else { return false }
        return shouldAutoClose(
            isVisible: isVisible,
            closing: closing,
            closeOnDeactivate: closeOnDeactivate,
            isPinned: isPinned
        )
    }

    public static func postMenuAction(
        isVisible: Bool,
        closing: Bool,
        closeOnDeactivate: Bool,
        isPinned: Bool,
        hasOpenPopupMenu: Bool,
        dismissRequested: Bool,
        menuSentAction: Bool,
        endedByKeyboard: Bool,
        mouseInVisibleCard: Bool,
        mouseInPopupMenu: Bool,
        needsKeyRestore: Bool
    ) -> PostMenuAction {
        guard isVisible, !closing, !hasOpenPopupMenu else { return .ignore }
        if closeOnDeactivate, !isPinned {
            if dismissRequested {
                return .close
            }
            if !menuSentAction && !endedByKeyboard && !mouseInVisibleCard && !mouseInPopupMenu {
                return .close
            }
        }
        return needsKeyRestore ? .restorePanelKey : .ignore
    }
}
