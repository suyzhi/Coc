import AppKit
import Combine
import CocCore
import CocSystem
import CocUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let windows = WindowManager()
    private lazy var actions = ActionCoordinator(windows: windows)
    private lazy var statusBar = StatusBarController(windows: windows, actions: actions)
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusBar.setup()

        HotkeyManager.shared.onTrigger = { [weak self] action in
            self?.actions.perform(action)
        }
        HotkeyManager.shared.reload(bindings: AppSettings.shared.hotkeyBindings)
        PasteboardWatcher.shared.start()
        SelectionReader.startObserving()

        // 快捷键设置变化时重新注册
        AppSettings.shared.$data
            .map(\.hotkeys)
            .removeDuplicates()
            .dropFirst()
            .sink { _ in DispatchQueue.main.async { HotkeyManager.shared.reload(bindings: AppSettings.shared.hotkeyBindings) } }
            .store(in: &cancellables)

        handleLaunchArguments(CommandLine.arguments)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppSettings.shared.saveNow()
        HistoryStore.shared.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windows.showInput()
        return false
    }

    private func handleLaunchArguments(_ args: [String]) {
        if let i = args.firstIndex(of: "--show"), i + 1 < args.count {
            // 调试用：启动后直接翻译一段文本
            windows.translateWindow.show(text: args[i + 1], mode: .selection)
        } else if let i = args.firstIndex(of: "--settings") {
            let tab = i + 1 < args.count ? SettingsTab(rawValue: args[i + 1]) : nil
            windows.openSettings(tab: tab)
        } else if args.contains("--welcome") || !AppSettings.shared.data.onboarded {
            windows.openWelcome()
        }
    }
}
