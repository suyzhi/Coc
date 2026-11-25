import AppKit

public enum Clipboard {
    @MainActor
    public static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        PasteboardWatcher.shared.ignoreOwnWrite()
    }

    @MainActor
    public static func readString() -> String? {
        NSPasteboard.general.string(forType: .string)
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
