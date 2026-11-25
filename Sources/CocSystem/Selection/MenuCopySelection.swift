import AppKit
import ApplicationServices

public enum MenuCopyResult {
    case text(String)
    case disabled
    case pressedNoChange
    case unavailable
}

/// 在目标应用菜单栏中查找快捷键为 ⌘C 的「拷贝」菜单项并触发，不受仍按着的修饰键和键盘布局影响。
public enum MenuCopySelection {
    @MainActor
    public static func read(from app: NSRunningApplication, trace: inout [String]) async -> MenuCopyResult {
        let el = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(el, 0.25)
        guard let item = copyMenuItem(el) else {
            trace.append("menu-missing")
            return .unavailable
        }
        if (AX.attr(item, kAXEnabledAttribute) as? Bool) == false {
            trace.append("menu-disabled")
            return .disabled
        }
        var pressed = false
        let text = await PasteboardSelection.capture(timeoutMs: 400) {
            pressed = AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
            return pressed
        }
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .text(text)
        }
        trace.append(pressed ? "menu-nochange" : "menu-press-failed")
        return pressed ? .pressedNoChange : .unavailable
    }

    private static func copyMenuItem(_ app: AXUIElement) -> AXUIElement? {
        guard let bar = AX.element(AX.attr(app, kAXMenuBarAttribute)) else { return nil }
        // 跳过苹果菜单；「编辑」通常是第 3 个，但不按标题匹配以兼容各种语言
        for top in AX.children(bar).dropFirst() {
            for menu in AX.children(top) {
                for item in AX.children(menu) {
                    guard let ch = AX.attr(item, kAXMenuItemCmdCharAttribute) as? String,
                          ch.uppercased() == "C",
                          (AX.attr(item, kAXMenuItemCmdModifiersAttribute) as? Int) == 0 else { continue }
                    return item
                }
            }
        }
        return nil
    }
}
