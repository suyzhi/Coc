import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum Permissions {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    @discardableResult
    static func requestAccessibility() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }

    static func requestScreenRecording() { CGRequestScreenCaptureAccess() }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// 清除系统中本应用的旧授权记录（签名变化后旧记录会显示“已开启”却不生效），再重新申请。
    static func resetAndRequest(accessibility: Bool) {
        let service = accessibility ? "Accessibility" : "ScreenCapture"
        let bundleID = Bundle.main.bundleIdentifier ?? "local.sdf2014.coc"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        p.arguments = ["reset", service, bundleID]
        try? p.run()
        p.waitUntilExit()
        if accessibility {
            requestAccessibility()
            openAccessibilitySettings()
        } else {
            requestScreenRecording()
            openScreenRecordingSettings()
        }
    }

    /// 屏幕录制权限需要重启应用后才会被系统识别。
    static func relaunch() {
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.6; /usr/bin/open \"\(path)\""]
        try? p.run()
        NSApp.terminate(nil)
    }

    static func openScreenRecordingSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
}

enum KeySimulator {
    static func press(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .combinedSessionState)
        // 让用户仍按着的快捷键修饰键（如 ⌥）不影响模拟的组合键
        src?.setLocalEventsFilterDuringSuppressionState([.permitLocalMouseEvents, .permitSystemDefinedEvents],
                                                        state: .eventSuppressionStateSuppressionInterval)
        let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    static func copy() { press(keyCode(for: "c", fallback: kVK_ANSI_C), flags: .maskCommand) }
    static func paste() { press(keyCode(for: "v", fallback: kVK_ANSI_V), flags: .maskCommand) }

    /// 按当前键盘布局找出按住 ⌘ 时产生指定字符的键位（Dvorak、Colemak 等布局下 ⌘C 不在 ANSI C 键上）。
    static func keyCode(for char: Character, fallback: Int) -> CGKeyCode {
        let sources = [TISCopyCurrentKeyboardLayoutInputSource(), TISCopyCurrentASCIICapableKeyboardLayoutInputSource()]
        for case let source? in sources {
            guard let ptr = TISGetInputSourceProperty(source.takeRetainedValue(), kTISPropertyUnicodeKeyLayoutData) else { continue }
            let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
            let found: CGKeyCode? = data.withUnsafeBytes { raw in
                guard let layout = raw.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
                let cmdState = UInt32(cmdKey >> 8) & 0xFF
                for code in UInt16(0)..<UInt16(128) {
                    var dead: UInt32 = 0
                    var chars = [UniChar](repeating: 0, count: 4)
                    var len = 0
                    let st = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), cmdState, UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
                    if st == noErr, len == 1, String(utf16CodeUnits: chars, count: 1).lowercased() == String(char) {
                        return CGKeyCode(code)
                    }
                }
                return nil
            }
            if let found { return found }
        }
        return CGKeyCode(fallback)
    }
}

/// 剪贴板快照：模拟 ⌘C 前保存，读取完毕后恢复，不污染用户剪贴板。
struct PasteboardSnapshot {
    private let items: [[NSPasteboard.PasteboardType: Data]]

    init(_ pb: NSPasteboard = .general) {
        items = (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for t in item.types { if let d = item.data(forType: t) { dict[t] = d } }
            return dict
        }
    }

    @MainActor
    func restore(_ pb: NSPasteboard = .general) {
        pb.clearContents()
        defer { PasteboardWatcher.shared.ignoreOwnWrite() }
        guard !items.isEmpty else { return }
        let restored: [NSPasteboardItem] = items.map { dict in
            let item = NSPasteboardItem()
            for (t, d) in dict { item.setData(d, forType: t) }
            return item
        }
        pb.writeObjects(restored)
    }
}

/// 记录剪贴板最近一次被其它应用改写的时间和当时的前台应用。
/// 终端里的 TUI 程序（Claude Code、vim/tmux 鼠标模式等）自己绘制选区，终端本身没有选中文本，
/// 辅助功能和 ⌘C 都拿不到；但它们通常在选中时就把文本写进剪贴板（OSC 52 / pbcopy），据此取词。
@MainActor
final class PasteboardWatcher {
    static let shared = PasteboardWatcher()

    private var lastCount = NSPasteboard.general.changeCount
    private var changedAt: Date?
    private var changedPID: pid_t?
    private var consumedCount = -1
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.3, repeats: true) { _ in
            MainActor.assumeIsolated { PasteboardWatcher.shared.poll() }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // 切到别的应用后，之前那次复制就不再算作“刚选中的文本”
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                let w = PasteboardWatcher.shared
                w.poll()
                if pid != w.changedPID { w.changedAt = nil }
            }
        }
    }

    private func poll() {
        let count = NSPasteboard.general.changeCount
        guard count != lastCount else { return }
        lastCount = count
        // 本应用窗口在前（如在翻译窗口里 ⌘C）时的改动不算
        if NSApp.keyWindow != nil {
            changedAt = nil
            return
        }
        changedAt = Date()
        changedPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    /// 本应用自己写剪贴板后调用，避免被当成其它应用的复制。
    func ignoreOwnWrite() {
        lastCount = NSPasteboard.general.changeCount
        changedAt = nil
    }

    /// 剪贴板在 `within` 秒内被 pid 对应的应用改写过、之后没切换过应用、且还没被取用时返回其文本；
    /// 每次改动只取用一次。
    func recentText(from pid: pid_t, within: TimeInterval) -> String? {
        poll()
        guard let changedAt, changedPID == pid, Date().timeIntervalSince(changedAt) <= within,
              lastCount != consumedCount else { return nil }
        consumedCount = lastCount
        return NSPasteboard.general.string(forType: .string)
    }
}

/// 辅助功能 API 的薄封装。
enum AX {
    static func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    static func param(_ e: AXUIElement, _ name: String, _ arg: CFTypeRef) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyParameterizedAttributeValue(e, name as CFString, arg, &v) == .success ? v : nil
    }

    static func element(_ v: CFTypeRef?) -> AXUIElement? {
        guard let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    static func children(_ e: AXUIElement) -> [AXUIElement] {
        (attr(e, kAXChildrenAttribute) as? [AnyObject] ?? []).compactMap { element($0) }
    }

    static func range(_ v: CFTypeRef?) -> CFRange? {
        guard let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CFRange()
        return AXValueGetValue(v as! AXValue, .cfRange, &r) ? r : nil
    }
}

/// 取词诊断日志（~/Library/Logs/Coc/selection.log）：只记录应用、方法和字数，不记录文本内容。
enum SelectionLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Coc/selection.log")

    static func write(_ line: String) {
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 256_000 {
            try? fm.removeItem(at: url)
        }
        let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime])
        let data = Data("\(stamp) \(line)\n".utf8)
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(data)
            try? h.close()
        } else {
            try? data.write(to: url)
        }
    }
}

enum SelectionReader {
    private static func blank(_ s: String?) -> Bool {
        s?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    /// 获取当前前台应用中选中的文本，按以下顺序尝试，前一种拿不到再用下一种：
    /// 1. 辅助功能：焦点元素的选中文本 / 选中范围 / 网页文本标记（必要时向上查找父元素）
    /// 2. 点击目标应用菜单栏里的「拷贝」（不受仍按着的 ⌥ 等修饰键和键盘布局影响）
    /// 3. 模拟 ⌘C
    /// 后两种会临时占用剪贴板，读取后立即恢复。
    @MainActor
    static func selectedText(allowCopyFallback: Bool) async -> String? {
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

    static func isTerminal(_ app: NSRunningApplication) -> Bool {
        guard let id = app.bundleIdentifier else { return false }
        return terminalIDs.contains(id) || id.lowercased().contains("term")
    }

    // MARK: 辅助功能

    /// 已经尝试开启过辅助功能树的进程（Electron / Chromium 默认不暴露网页内容的辅助功能信息）。
    @MainActor private static var axEnabledPIDs: Set<pid_t> = []

    @MainActor
    static func viaAccessibility(_ app: NSRunningApplication?, trace: inout [String]) -> String? {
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
    static func startObserving() {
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

    enum Engine { case electron, chromium, native }

    /// 根据 Contents/Frameworks 判断应用内核：Electron 带 “Electron Framework”，
    /// Chrome / Edge / Brave / Vivaldi / Arc 等带 “<名称> Framework.framework”。
    static func engine(of app: NSRunningApplication) -> Engine {
        guard let dir = app.bundleURL?.appendingPathComponent("Contents/Frameworks"),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return .native }
        if names.contains("Electron Framework.framework") { return .electron }
        let chromium = ["Google Chrome", "Microsoft Edge", "Brave Browser", "Vivaldi", "Chromium", "Opera", "Arc", "Thorium", "Yandex"]
        if names.contains(where: { n in n.hasSuffix(" Framework.framework") && chromium.contains { n.hasPrefix($0) } }) {
            return .chromium
        }
        return .native
    }

    // MARK: 菜单栏「拷贝」

    enum MenuCopyResult { case text(String), disabled, pressedNoChange, unavailable }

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

    // MARK: 模拟 ⌘C

    @MainActor
    static func viaCopy(timeoutMs: UInt64 = 500) async -> String? {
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
    static func replaceSelection(with text: String) async {
        let pb = NSPasteboard.general
        let snapshot = PasteboardSnapshot(pb)
        pb.clearContents()
        pb.setString(text, forType: .string)
        KeySimulator.paste()
        try? await Task.sleep(nanoseconds: 350_000_000)
        snapshot.restore(pb)
    }
}
