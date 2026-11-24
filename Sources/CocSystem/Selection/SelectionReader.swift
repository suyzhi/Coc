import AppKit
import ApplicationServices

public enum SelectionReader {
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
        if let t = viaAccessibility(target, trace: &trace), !blank(t) {
            trace.append("→ax(\(t.count))")
            return t
        }
        if let target, isTerminal(target),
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
            switch await viaMenuCopy(target, trace: &trace) {
            case .text(let t):
                trace.append("→menu(\(t.count))")
                return t
            case .pressedNoChange where engine(of: target) == .native:
                // 原生应用点了「拷贝」剪贴板却没变，说明确实没有选中内容
                trace.append("→none")
                return nil
            case .disabled, .pressedNoChange:
                keyWait = 250
            case .unavailable:
                break
            }
        }
        if let t = await viaCopy(timeoutMs: keyWait), !blank(t) {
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

    private static let terminalIDs: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "dev.warp.Warp", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "org.alacritty", "io.alacritty", "com.github.wez.wezterm", "co.zeit.hyper",
        "org.tabby", "com.termius-dmg.mac", "com.termius.mac", "com.raphaelamorim.rio",
    ]

    public static func isTerminalBundleID(_ id: String?) -> Bool {
        guard let id else { return false }
        return terminalIDs.contains(id) || id.lowercased().contains("term")
    }

    public static func isTerminal(_ app: NSRunningApplication) -> Bool {
        isTerminalBundleID(app.bundleIdentifier)
    }

    // MARK: - 辅助功能

    /// 已经尝试开启过辅助功能树的进程（Electron / Chromium 默认不暴露网页内容的辅助功能信息）。
    @MainActor private static var axEnabledPIDs: Set<pid_t> = []

    @MainActor
    public static func viaAccessibility(_ app: NSRunningApplication?, trace: inout [String]) -> String? {
        var roots: [AXUIElement] = []
        if let app {
            let el = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(el, 0.25)
            enableAccessibilityTree(el, app: app, trace: &trace)
            roots.append(el)
        }
        // 新系统上系统级元素取焦点常返回 kAXErrorCannotComplete，仅作兜底
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        roots.append(system)

        for root in roots {
            var focusedRef: CFTypeRef?
            let err = AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focusedRef)
            guard err == .success, let focused = AX.element(focusedRef) else {
                trace.append("focus-err=\(err.rawValue)")
                // Safari 等点击网页里不可聚焦的正文后没有焦点元素，选区在窗口里的 AXWebArea 上
                if root !== system, let web = webArea(in: root), let (text, how) = selection(in: web) {
                    trace.append("ax:webarea-\(how)")
                    return text
                }
                continue
            }
            AXUIElementSetMessagingTimeout(focused, 0.25)
            trace.append("role=\(AX.attr(focused, kAXRoleAttribute) as? String ?? "?")")
            // 焦点可能落在网页里的链接、按钮等子元素上，选区信息在外层的文本区或 AXWebArea 上
            var element: AXUIElement? = focused
            for depth in 0..<6 {
                guard let e = element else { break }
                if let (text, how) = selection(in: e) {
                    trace.append("ax:\(how)@\(depth)")
                    return text
                }
                element = AX.element(AX.attr(e, kAXParentAttribute))
                if let p = element, (AX.attr(p, kAXRoleAttribute) as? String) == kAXApplicationRole { break }
            }
            trace.append("ax-empty")
            return nil
        }
        return nil
    }

    /// 在应用的焦点窗口里广度优先查找第一个 AXWebArea（最多访问 300 个元素）。
    private static func webArea(in app: AXUIElement) -> AXUIElement? {
        guard let window = AX.element(AX.attr(app, kAXFocusedWindowAttribute)) else { return nil }
        var queue = [window]
        var head = 0
        while head < queue.count, head < 300 {
            let e = queue[head]
            head += 1
            if (AX.attr(e, kAXRoleAttribute) as? String) == "AXWebArea" { return e }
            queue += AX.children(e)
        }
        return nil
    }

    /// 依次读取元素的选中文本、选中范围、网页文本标记范围。
    private static func selection(in e: AXUIElement) -> (String, String)? {
        if let s = AX.attr(e, kAXSelectedTextAttribute) as? String, !blank(s) { return (s, "text") }
        if let rv = AX.attr(e, kAXSelectedTextRangeAttribute), let r = AX.range(rv), r.length > 0 {
            if let s = AX.param(e, kAXStringForRangeParameterizedAttribute, rv) as? String, !blank(s) { return (s, "range") }
            if let v = AX.attr(e, kAXValueAttribute) as? String {
                let ns = v as NSString
                if r.location >= 0, r.location + r.length <= ns.length {
                    let s = ns.substring(with: NSRange(location: r.location, length: r.length))
                    if !blank(s) { return (s, "value") }
                }
            }
        }
        // WebKit / Chromium 网页内容（Safari、Chrome、邮件、各类 WebView）
        if let marker = AX.attr(e, "AXSelectedTextMarkerRange"),
           let s = AX.param(e, "AXStringForTextMarkerRange", marker) as? String, !blank(s) {
            return (s, "marker")
        }
        return nil
    }

    /// 应用切到前台时就提前打开辅助功能树：Chromium 建树是异步的，等到按快捷键时才打开，第一次会读不到。
    @MainActor
    public static func startObserving() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != getpid() else { return }
            MainActor.assumeIsolated {
                guard Permissions.accessibilityGranted else { return }
                var trace: [String] = []
                enableAccessibilityTree(AXUIElementCreateApplication(app.processIdentifier), app: app, trace: &trace)
                if !trace.isEmpty {
                    SelectionLog.write("activate app=\(app.bundleIdentifier ?? "?") " + trace.joined(separator: " "))
                }
            }
        }
    }

    /// Electron 应用要设置 AXManualAccessibility、Chromium 浏览器要设置 AXEnhancedUserInterface
    /// 才会生成网页内容的辅助功能树；只对这两类应用设置一次，避免影响其它应用的窗口动画。
    @MainActor
    private static func enableAccessibilityTree(_ el: AXUIElement, app: NSRunningApplication, trace: inout [String]) {
        let pid = app.processIdentifier
        guard !axEnabledPIDs.contains(pid) else { return }
        let attribute: String
        switch engine(of: app) {
        case .electron: attribute = "AXManualAccessibility"
        case .chromium: attribute = "AXEnhancedUserInterface"
        case .native:
            axEnabledPIDs.insert(pid)
            return
        }
        AXUIElementSetMessagingTimeout(el, 0.25)
        let r = AXUIElementSetAttributeValue(el, attribute as CFString, kCFBooleanTrue)
        trace.append("\(attribute)=\(r.rawValue)")
        // Chromium 设置成功也会返回“未实现”；应用刚启动还没就绪时返回其它错误，下次再试
        if r == .success || r == .notImplemented || r == .attributeUnsupported {
            axEnabledPIDs.insert(pid)
        }
    }

    public enum Engine: Equatable, Sendable { case electron, chromium, native }

    /// 根据 Contents/Frameworks 判断应用内核：Electron 带 “Electron Framework”，
    /// Chrome / Edge / Brave / Vivaldi / Arc 等带 “<名称> Framework.framework”。
    public static func engine(of app: NSRunningApplication) -> Engine {
        guard let dir = app.bundleURL?.appendingPathComponent("Contents/Frameworks"),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return .native }
        if names.contains("Electron Framework.framework") { return .electron }
        let chromium = ["Google Chrome", "Microsoft Edge", "Brave Browser", "Vivaldi", "Chromium", "Opera", "Arc", "Thorium", "Yandex"]
        if names.contains(where: { n in n.hasSuffix(" Framework.framework") && chromium.contains { n.hasPrefix($0) } }) {
            return .chromium
        }
        return .native
    }

    // MARK: - 菜单栏「拷贝」

    public enum MenuCopyResult { case text(String), disabled, pressedNoChange, unavailable }

    /// 在目标应用菜单栏中找快捷键为 ⌘C 的菜单项并点击，不受仍按着的修饰键和键盘布局影响。
    @MainActor
    private static func viaMenuCopy(_ app: NSRunningApplication, trace: inout [String]) async -> MenuCopyResult {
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
        let text = await capturePasteboard(timeoutMs: 400) {
            pressed = AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
            return pressed
        }
        if let text, !blank(text) { return .text(text) }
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

    // MARK: - 模拟 ⌘C

    @MainActor
    public static func viaCopy(timeoutMs: UInt64 = 500) async -> String? {
        await capturePasteboard(timeoutMs: timeoutMs) { KeySimulator.copy(); return true }
    }

    /// 执行一次“拷贝”动作，等待目标应用写入剪贴板后读出文本，并恢复原剪贴板内容。
    @MainActor
    private static func capturePasteboard(timeoutMs: UInt64, _ trigger: () -> Bool) async -> String? {
        let pb = NSPasteboard.general
        let snapshot = PasteboardSnapshot(pb)
        let before = pb.changeCount
        guard trigger() else { return nil }
        // 等待目标应用写入剪贴板
        var text: String?
        for _ in 0..<max(1, timeoutMs / 20) {
            try? await Task.sleep(nanoseconds: 20_000_000)
            if pb.changeCount != before {
                try? await Task.sleep(nanoseconds: 15_000_000)
                text = pb.string(forType: .string)
                break
            }
        }
        if pb.changeCount != before { snapshot.restore(pb) }
        return text
    }

    /// 用给定文本替换当前选中内容（写剪贴板 → ⌘V → 恢复剪贴板）。
    @MainActor
    public static func replaceSelection(with text: String) async {
        let pb = NSPasteboard.general
        let snapshot = PasteboardSnapshot(pb)
        pb.clearContents()
        pb.setString(text, forType: .string)
        KeySimulator.paste()
        try? await Task.sleep(nanoseconds: 350_000_000)
        snapshot.restore(pb)
    }
}
