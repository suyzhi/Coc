import AppKit
import SwiftUI
import CocCore
import CocUI

/// 统一管理应用的全部窗口生命周期（翻译面板、偏好设置、历史记录、欢迎引导）。
@MainActor
final class WindowManager {
    private var welcomeWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var settingsTabs: SettingsTabController?
    private var historyWindow: NSWindow?

    var translateWindow: TranslateWindowController { .shared }

    init() {
        translateWindow.onOpenSettings = { [weak self] in self?.openSettings() }
        translateWindow.onOpenHistory = { [weak self] in self?.openHistory() }
    }

    func showInput() {
        translateWindow.showInput()
    }

    func toggleInputWindow() {
        if translateWindow.isVisible && translateWindow.vm.mode == .input {
            translateWindow.close()
        } else {
            translateWindow.showInput()
        }
    }

    func openSettings(tab: SettingsTab? = nil) {
        if settingsWindow == nil {
            let tabs = SettingsTabController(
                onOpenHistory: { [weak self] in self?.openHistory() },
                onOpenWelcome: { [weak self] in self?.openWelcome() }
            )
            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.setContentSize(SettingsTab.windowSize)
            w.minSize = NSSize(width: 760, height: 540)
            w.title = "Coc 偏好设置"
            w.center()
            settingsWindow = w
            settingsTabs = tabs
        }
        if let tab { settingsTabs?.select(tab) }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func openWelcome() {
        if welcomeWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 600),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: WelcomeView(onDone: { [weak self] in
                self?.welcomeWindow?.close()
                Toast.show("选中任意文本，按 ⌥D 试试", symbol: "sparkles")
            }))
            w.center()
            welcomeWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }

    func openHistory() {
        if historyWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 560),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "历史记录与收藏"
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: HistoryView(onRetranslate: { [weak self] item in
                self?.translateWindow.show(text: item.source, mode: .history)
            }))
            w.setContentSize(NSSize(width: 860, height: 560))
            w.center()
            historyWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        historyWindow?.makeKeyAndOrderFront(nil)
    }
}
