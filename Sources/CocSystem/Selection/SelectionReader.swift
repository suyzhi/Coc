import AppKit

/// 选区读取协调器：按优先级依次尝试本应用选区、辅助功能、终端剪贴板、菜单「拷贝」与模拟 ⌘C。
public enum SelectionReader {
    public typealias Engine = AppEngine

    private static func blank(_ s: String?) -> Bool {
        s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    /// 获取当前前台应用中选中的文本，按以下顺序尝试，前一种拿不到再用下一种：
    /// 1. 辅助功能：焦点元素的选中文本 / 选中范围 / 网页文本标记（必要时向上查找父元素）
    /// 2. 终端 TUI 最近写入剪贴板的选区
    /// 3. 点击目标应用菜单栏里的「拷贝」（不受仍按着的 ⌥ 等修饰键和键盘布局影响）
    /// 4. 模拟 ⌘C
    /// 后两种会临时占用剪贴板，读取后立即恢复。
    @MainActor
    public static func selectedText(allowCopyFallback: Bool) async -> String? {
        let front = NSWorkspace.shared.frontmostApplication
        let target = front?.processIdentifier == getpid() ? nil : front
        var trace = ["app=\(target?.bundleIdentifier ?? front?.bundleIdentifier ?? "?")"]
        defer { SelectionLog.write(trace.joined(separator: " ")) }

        // 本应用窗口（翻译面板是非激活面板，前台应用仍是别人）里选中的文字
        if let t = ownSelection(), !blank(t) {
            trace.append("→own(\(t.count))")
            return t
        }
        guard Permissions.accessibilityGranted else {
            trace.append("no-ax-permission")
            return nil
        }
        if let t = AccessibilitySelection.read(from: target, trace: &trace), !blank(t) {
            trace.append("→ax(\(t.count))")
            return t
        }
        if let target, AppInspector.isTerminal(target),
           let t = PasteboardWatcher.shared.recentText(from: target.processIdentifier, within: 60), !blank(t) {
            trace.append("→terminal-clipboard(\(t.count))")
            return t
        }
        guard allowCopyFallback else {
            trace.append("→none(copy-off)")
            return nil
        }
        // 菜单「拷贝」不可用或结果存疑时才模拟 ⌘C；菜单状态可能滞后，此时只短暂等待
        var keyWait: UInt64 = 500
        if let target {
            switch await MenuCopySelection.read(from: target, trace: &trace) {
            case .text(let t):
                trace.append("→menu(\(t.count))")
                return t
            case .pressedNoChange where AppInspector.engine(of: target) == .native:
                // 原生应用点了「拷贝」剪贴板却没变，说明确实没有选中内容
                trace.append("→none")
                return nil
            case .disabled, .pressedNoChange:
                keyWait = 250
            case .unavailable:
                break
            }
        }
        if let t = await PasteboardSelection.viaCopy(timeoutMs: keyWait), !blank(t) {
            trace.append("→cmdC(\(t.count))")
            return t
        }
        trace.append("→none")
        return nil
    }

    /// 本应用 key 窗口中文本视图（输入框、可选择的结果文字）的选中内容。
    @MainActor
    private static func ownSelection() -> String? {
        guard let tv = NSApp.keyWindow?.firstResponder as? NSTextView else { return nil }
        let ns = tv.string as NSString
        let parts = tv.selectedRanges.map(\.rangeValue).filter { $0.length > 0 && NSMaxRange($0) <= ns.length }
        guard !parts.isEmpty else { return nil }
        return parts.map { ns.substring(with: $0) }.joined(separator: "\n")
    }

    // MARK: - 便捷转发（保持对外接口清晰统一）

    public static func isTerminalBundleID(_ id: String?) -> Bool { AppInspector.isTerminalBundleID(id) }
    public static func isTerminal(_ app: NSRunningApplication) -> Bool { AppInspector.isTerminal(app) }
    public static func engine(of app: NSRunningApplication) -> AppEngine { AppInspector.engine(of: app) }

    @MainActor
    public static func viaAccessibility(_ app: NSRunningApplication?, trace: inout [String]) -> String? {
        AccessibilitySelection.read(from: app, trace: &trace)
    }

    @MainActor
    public static func startObserving() {
        AccessibilitySelection.startObserving()
    }

    @MainActor
    public static func viaCopy(timeoutMs: UInt64 = 500) async -> String? {
        await PasteboardSelection.viaCopy(timeoutMs: timeoutMs)
    }

    @MainActor
    public static func replaceSelection(with text: String) async {
        await PasteboardSelection.replaceSelection(with: text)
    }
}
