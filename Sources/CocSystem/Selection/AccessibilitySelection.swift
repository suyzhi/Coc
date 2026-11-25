import AppKit
import ApplicationServices

/// 基于 macOS Accessibility API 的选区读取与 Chromium/Electron 辅助功能树预热。
public enum AccessibilitySelection {
    /// 已经尝试开启过辅助功能树的进程（Electron / Chromium 默认不暴露网页内容的辅助功能信息）。
    @MainActor private static var axEnabledPIDs: Set<pid_t> = []

    private static func isBlank(_ s: String?) -> Bool {
        s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    @MainActor
    public static func read(from app: NSRunningApplication?, trace: inout [String]) -> String? {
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
        switch AppInspector.engine(of: app) {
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
        if let s = AX.attr(e, kAXSelectedTextAttribute) as? String, !isBlank(s) { return (s, "text") }
        if let rv = AX.attr(e, kAXSelectedTextRangeAttribute), let r = AX.range(rv), r.length > 0 {
            if let s = AX.param(e, kAXStringForRangeParameterizedAttribute, rv) as? String, !isBlank(s) { return (s, "range") }
            if let v = AX.attr(e, kAXValueAttribute) as? String {
                let ns = v as NSString
                if r.location >= 0, r.location + r.length <= ns.length {
                    let s = ns.substring(with: NSRange(location: r.location, length: r.length))
                    if !isBlank(s) { return (s, "value") }
                }
            }
        }
        // WebKit / Chromium 网页内容（Safari、Chrome、邮件、各类 WebView）
        if let marker = AX.attr(e, "AXSelectedTextMarkerRange"),
           let s = AX.param(e, "AXStringForTextMarkerRange", marker) as? String, !isBlank(s) {
            return (s, "marker")
        }
        return nil
    }
}
