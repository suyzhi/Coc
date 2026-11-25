import AppKit

/// 临时借用剪贴板实现选区读取与选区替换，并在操作完成后立即恢复原剪贴板内容。
public enum PasteboardSelection {
    @MainActor
    public static func viaCopy(timeoutMs: UInt64 = 500) async -> String? {
        await capture(timeoutMs: timeoutMs) {
            KeySimulator.copy()
            return true
        }
    }

    /// 执行一次“拷贝”动作，等待目标应用写入剪贴板后读出文本，并恢复原剪贴板内容。
    @MainActor
    public static func capture(timeoutMs: UInt64, _ trigger: () -> Bool) async -> String? {
        let pb = NSPasteboard.general
        let snapshot = PasteboardSnapshot(pb)
        let before = pb.changeCount
        guard trigger() else { return nil }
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
