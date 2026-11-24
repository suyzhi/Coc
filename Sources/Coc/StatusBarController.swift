import AppKit
import CocCore
import CocSystem

/// 管理菜单栏图标、右键菜单及 LSUIElement 应用的隐藏主菜单（让 ⌘C/⌘V/⌘A/⌘Z 生效）。
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let windows: WindowManager
    private let actions: ActionCoordinator
    private var statusItem: NSStatusItem!
    private let statusMenu = NSMenu()

    init(windows: WindowManager, actions: ActionCoordinator) {
        self.windows = windows
        self.actions = actions
        super.init()
    }

    func setup() {
        buildMainMenu()
        buildStatusItem()
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let img = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "Coc")
            img?.isTemplate = true
            button.image = img
            button.target = self
            button.action = #selector(statusClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Coc 翻译\n左键：输入翻译　右键：菜单"
        }
        statusMenu.delegate = self
    }

    /// 左键直接打开/关闭输入翻译，右键（或按住 ⌃/⌥）显示菜单。
    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
            || event?.modifierFlags.contains(.option) == true
            || !AppSettings.shared.data.statusClickOpensInput
        if wantsMenu {
            statusItem.menu = statusMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            windows.toggleInputWindow()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusMenu else { return }
        menu.removeAllItems()
        for action in HotkeyAction.allCases {
            let item = NSMenuItem(title: action.title, action: #selector(menuAction(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action.rawValue
            item.image = NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)
            if let combo = AppSettings.shared.combo(for: action) {
                item.title = "\(action.title)\t\(combo.display)"
                let para = NSMutableParagraphStyle()
                para.tabStops = [NSTextTab(textAlignment: .right, location: 260)]
                item.attributedTitle = NSAttributedString(string: item.title, attributes: [
                    .paragraphStyle: para, .font: NSFont.menuFont(ofSize: 0),
                ])
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        addItem(menu, "历史记录与收藏…", #selector(openHistoryAction), symbol: "clock.arrow.circlepath")
        addItem(menu, "偏好设置…", #selector(openSettingsAction), key: ",", symbol: "gearshape")
        if !Permissions.accessibilityGranted {
            menu.addItem(.separator())
            addItem(menu, "⚠️ 授予辅助功能权限（划词需要）", #selector(grantAX))
        }
        if !HotkeyManager.shared.failures.isEmpty {
            let names = HotkeyManager.shared.failures.map(\.title).joined(separator: "、")
            let item = NSMenuItem(title: "⚠️ 快捷键注册失败：\(names)", action: #selector(openShortcuts), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        addItem(menu, "退出 Coc", #selector(quit), key: "q")
    }

    private func addItem(_ menu: NSMenu, _ title: String, _ sel: Selector, key: String = "", symbol: String? = nil) {
        let item = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        item.target = self
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        menu.addItem(item)
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let action = HotkeyAction(rawValue: raw) else { return }
        // 等菜单完全关闭、焦点回到原应用后再执行（划词需要）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.actions.perform(action) }
    }

    @objc private func openHistoryAction() { windows.openHistory() }
    @objc private func openSettingsAction() { windows.openSettings() }
    @objc private func openShortcuts() { windows.openSettings(tab: .shortcuts) }
    @objc private func grantAX() {
        Permissions.requestAccessibility()
        Permissions.openAccessibilitySettings()
    }
    @objc private func quit() { NSApp.terminate(nil) }

    /// LSUIElement 应用没有可见菜单栏，但需要主菜单让 ⌘C/⌘V/⌘A/⌘Z 等在文本框中生效。
    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let prefs = NSMenuItem(title: "偏好设置…", action: #selector(openSettingsAction), keyEquivalent: ",")
        prefs.target = self
        appMenu.addItem(prefs)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "退出 Coc", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "编辑")
        edit.addItem(NSMenuItem(title: "撤销", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(NSMenuItem(title: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenu.addItem(NSMenuItem(title: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }
}
