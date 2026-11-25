import Foundation

public enum AppPaths {
    public static let defaultBundleIdentifier = "local.sdf2014.coc"

    public static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? defaultBundleIdentifier
    }

    public static let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Coc", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    public static let settings = supportDir.appendingPathComponent("settings.json")
    public static let history = supportDir.appendingPathComponent("history.json")
    public static let selectionLog = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Coc/selection.log")
}
