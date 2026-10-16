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

    static func copy() { press(CGKeyCode(kVK_ANSI_C), flags: .maskCommand) }
    static func paste() { press(CGKeyCode(kVK_ANSI_V), flags: .maskCommand) }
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

    func restore(_ pb: NSPasteboard = .general) {
        pb.clearContents()
        guard !items.isEmpty else { return }
        let restored: [NSPasteboardItem] = items.map { dict in
            let item = NSPasteboardItem()
            for (t, d) in dict { item.setData(d, forType: t) }
            return item
        }
        pb.writeObjects(restored)
    }
}

enum SelectionReader {
    /// 获取当前前台应用中选中的文本：先走辅助功能 API，失败再模拟 ⌘C。
    @MainActor
    static func selectedText(allowCopyFallback: Bool) async -> String? {
        if let t = viaAccessibility(), !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return t
        }
        guard allowCopyFallback, Permissions.accessibilityGranted else { return nil }
        return await viaCopy()
    }

    static func viaAccessibility() -> String? {
        guard Permissions.accessibilityGranted else { return nil }
        // 新系统上系统级元素取焦点会直接返回 kAXErrorCannotComplete，先从前台应用取，失败再退回系统级
        var roots: [AXUIElement] = []
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() {
            roots.append(AXUIElementCreateApplication(front.processIdentifier))
        }
        roots.append(AXUIElementCreateSystemWide())
        for root in roots {
            AXUIElementSetMessagingTimeout(root, 0.3)
            var focused: CFTypeRef?
            guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
                  let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { continue }
            let element = focused as! AXUIElement
            AXUIElementSetMessagingTimeout(element, 0.3)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success else { continue }
            return value as? String
        }
        return nil
    }

    @MainActor
    static func viaCopy() async -> String? {
        let pb = NSPasteboard.general
        let snapshot = PasteboardSnapshot(pb)
        let before = pb.changeCount
        KeySimulator.copy()
        // 最多等待约 400ms 让目标应用写入剪贴板
        var text: String?
        for _ in 0..<20 {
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
