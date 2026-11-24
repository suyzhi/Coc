import AppKit
import ApplicationServices

public enum Permissions {
    public static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    @discardableResult
    public static func requestAccessibility() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    public static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }

    public static func requestScreenRecording() { CGRequestScreenCaptureAccess() }

    public static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// 清除系统中本应用的旧授权记录（签名变化后旧记录会显示“已开启”却不生效），再重新申请。
    public static func resetAndRequest(accessibility: Bool) {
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
    public static func relaunch() {
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.6; /usr/bin/open \"\(path)\""]
        try? p.run()
        NSApp.terminate(nil)
    }

    public static func openScreenRecordingSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
}
