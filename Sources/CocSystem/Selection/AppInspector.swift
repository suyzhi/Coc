import AppKit

/// 目标应用的运行内核分类，用于决定辅助功能树预热策略与拷贝回退行为。
public enum AppEngine: Equatable, Sendable {
    case electron
    case chromium
    case native
}

public enum AppInspector {
    private static let terminalIDs: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "dev.warp.Warp", "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty", "org.alacritty", "io.alacritty", "com.github.wez.wezterm", "co.zeit.hyper",
        "org.tabby", "com.termius-dmg.mac", "com.termius.mac", "com.raphaelamorim.rio",
    ]

    private static let chromiumFrameworkPrefixes = [
        "Google Chrome", "Microsoft Edge", "Brave Browser", "Vivaldi",
        "Chromium", "Opera", "Arc", "Thorium", "Yandex",
    ]

    public static func isTerminalBundleID(_ id: String?) -> Bool {
        guard let id else { return false }
        return terminalIDs.contains(id) || id.lowercased().contains("term")
    }

    public static func isTerminal(_ app: NSRunningApplication) -> Bool {
        isTerminalBundleID(app.bundleIdentifier)
    }

    /// 根据 `Contents/Frameworks` 目录内容判断应用内核。
    public static func engine(forFrameworkNames names: [String]) -> AppEngine {
        if names.contains("Electron Framework.framework") { return .electron }
        if names.contains(where: { name in
            name.hasSuffix(" Framework.framework") && chromiumFrameworkPrefixes.contains { name.hasPrefix($0) }
        }) {
            return .chromium
        }
        return .native
    }

    public static func engine(of app: NSRunningApplication) -> AppEngine {
        guard let dir = app.bundleURL?.appendingPathComponent("Contents/Frameworks"),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return .native }
        return engine(forFrameworkNames: names)
    }
}
