import AppKit

public enum Clipboard {
    @MainActor
    public static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        PasteboardWatcher.shared.ignoreOwnWrite()
    }
}

/// 剪贴板快照：模拟 ⌘C 前保存，读取完毕后恢复，不污染用户剪贴板。
public struct PasteboardSnapshot {
    private let items: [[NSPasteboard.PasteboardType: Data]]

    public init(_ pb: NSPasteboard = .general) {
        items = (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for t in item.types { if let d = item.data(forType: t) { dict[t] = d } }
            return dict
        }
    }

    @MainActor
    public func restore(_ pb: NSPasteboard = .general) {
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
public final class PasteboardWatcher {
    public static let shared = PasteboardWatcher()

    private var lastCount = NSPasteboard.general.changeCount
    private var changedAt: Date?
    private var changedPID: pid_t?
    private var consumedCount = -1
    private var timer: Timer?

    private init() {}

    public func start() {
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
    public func ignoreOwnWrite() {
        lastCount = NSPasteboard.general.changeCount
        changedAt = nil
    }

    /// 剪贴板在 `within` 秒内被 pid 对应的应用改写过、之后没切换过应用、且还没被取用时返回其文本；
    /// 每次改动只取用一次。
    public func recentText(from pid: pid_t, within: TimeInterval) -> String? {
        poll()
        guard let changedAt, changedPID == pid, Date().timeIntervalSince(changedAt) <= within,
              lastCount != consumedCount else { return nil }
        consumedCount = lastCount
        return NSPasteboard.general.string(forType: .string)
    }
}
