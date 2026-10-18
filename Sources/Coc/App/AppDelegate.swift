import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static weak var shared: AppDelegate?

    private var statusItem: NSStatusItem!
    private let statusMenu = NSMenu()
    private var welcomeWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
    private var translateWindow: TranslateWindowController { .shared }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        buildStatusItem()

        translateWindow.onOpenSettings = { [weak self] in self?.openSettings() }
        translateWindow.onOpenHistory = { [weak self] in self?.openHistory() }

        HotkeyManager.shared.onTrigger = { [weak self] action in self?.perform(action) }
        HotkeyManager.shared.reload()
        PasteboardWatcher.shared.start()
        SelectionReader.startObserving()
        // 快捷键设置变化时重新注册
        AppSettings.shared.$data
            .map(\.hotkeys)
            .removeDuplicates()
            .dropFirst()
            .sink { _ in DispatchQueue.main.async { HotkeyManager.shared.reload() } }
            .store(in: &cancellables)

        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--show"), i + 1 < args.count {
            // 调试用：启动后直接翻译一段文本
            translateWindow.show(text: args[i + 1], mode: .selection)
        } else if let i = args.firstIndex(of: "--settings") {
            let tab = i + 1 < args.count ? SettingsTab(rawValue: args[i + 1]) : nil
            openSettings(tab: tab)
        } else if args.contains("--welcome") || !AppSettings.shared.data.onboarded {
            openWelcome()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppSettings.shared.saveNow()
        HistoryStore.shared.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        translateWindow.showInput()
        return false
    }

    // MARK: - 动作

    func perform(_ action: HotkeyAction) {
        switch action {
        case .selection: translateSelection()
        case .input: translateWindow.showInput()
        case .screenshot: screenshotTranslate()
        case .clipboard: clipboardTranslate()
        case .ocr: silentOCR()
        case .replace: replaceSelection()
        }
    }

    private func translateSelection() {
        Task { @MainActor in
            let settings = AppSettings.shared.data
            let raw = await SelectionReader.selectedText(allowCopyFallback: settings.useCopyFallback)
            if let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                translateWindow.show(text: TextProcessor.prepare(raw), mode: .selection)
            } else {
                let hint = Permissions.accessibilityGranted
                    ? "未获取到选中的文本，可直接输入"
                    : "未获取到选中文本：请在「设置 → 权限与关于」中授予辅助功能权限"
                translateWindow.show(text: "", mode: .input, translate: false, hint: hint)
            }
        }
    }

    private func clipboardTranslate() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translateWindow.show(text: "", mode: .clipboard, translate: false, hint: "剪贴板中没有文本")
        } else {
            translateWindow.show(text: TextProcessor.prepare(text), mode: .clipboard)
        }
    }

    private func captureAndRecognize() async -> String? {
        if !Permissions.screenRecordingGranted {
            Permissions.requestScreenRecording()
        }
        if translateWindow.isVisible && !translateWindow.vm.pinned { translateWindow.close() }
        guard let image = await ScreenCapture.captureRegion() else { return nil }
        let s = AppSettings.shared.data
        do {
            return try await OCR.recognize(image, languages: s.ocrLanguages, mergeParagraphs: s.ocrMergeParagraphs)
        } catch {
            Toast.show("文字识别失败：\(error.localizedDescription)", symbol: "xmark.octagon")
            return nil
        }
    }

    private func screenshotTranslate() {
        Task { @MainActor in
            guard let text = await captureAndRecognize() else { return }
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let hint = Permissions.screenRecordingGranted ? "没有识别到文字" : "没有识别到文字：可能缺少「屏幕录制」权限"
                translateWindow.show(text: "", mode: .screenshot, translate: false, hint: hint)
            } else {
                translateWindow.show(text: TextProcessor.prepare(text), mode: .screenshot)
            }
        }
    }

    private func silentOCR() {
        Task { @MainActor in
            guard let text = await captureAndRecognize() else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                Toast.show("没有识别到文字", symbol: "text.magnifyingglass")
                return
            }
            Clipboard.copy(trimmed)
            if AppSettings.shared.data.ocrShowHUD {
                Toast.show("已复制识别文字（\(trimmed.count) 字）", symbol: "text.viewfinder")
            }
        }
    }

    private func replaceSelection() {
        Task { @MainActor in
            guard Permissions.accessibilityGranted else {
                Permissions.requestAccessibility()
                Toast.show("需要辅助功能权限", symbol: "lock.shield")
                return
            }
            guard let raw = await SelectionReader.selectedText(allowCopyFallback: true),
                  !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                Toast.show("没有选中文本", symbol: "character.cursor.ibeam")
                return
            }
            let services = AppSettings.shared.enabledServices
            guard let service = services.first(where: { !$0.manualTrigger }) ?? services.first else {
                Toast.show("没有可用的翻译服务", symbol: "exclamationmark.triangle")
                return
            }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let det = LanguageDetector.detect(text)
            let s = AppSettings.shared.data
            let to = TranslationViewModel.sameFamily(det, s.primaryLanguage) ? s.secondaryLanguage : s.primaryLanguage
            let req = TranslateRequest(text: text, from: .auto, detected: det, to: to, isWord: false)
            Toast.show("正在用 \(service.name) 翻译…", symbol: "hourglass")
            do {
                let result = try await TranslatorHub.translate(service, req)
                guard !result.isEmpty else { throw TranslateError("结果为空") }
                await SelectionReader.replaceSelection(with: result)
                Toast.show("已替换为\(to.displayName)")
            } catch {
                Toast.show("翻译失败：\(error.localizedDescription)", symbol: "xmark.octagon")
            }
        }
    }

    // MARK: - 窗口

    private var settingsTabs: SettingsTabController?

    func openSettings(tab: SettingsTab? = nil) {
        if settingsWindow == nil {
            let tabs = SettingsTabController()
            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.toolbarStyle = .preference
            w.isReleasedWhenClosed = false
            w.setContentSize(SettingsTab.general.size)
            // 默认标签页在窗口创建前就已选中，不会触发 didSelect，需要手动设置标题
            w.title = SettingsTab.general.title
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

    // MARK: - 菜单栏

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
        } else if translateWindow.isVisible && translateWindow.vm.mode == .input {
            translateWindow.close()
        } else {
            translateWindow.showInput()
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.perform(action) }
    }

    @objc private func openHistoryAction() { openHistory() }
    @objc private func openSettingsAction() { openSettings() }
    @objc private func openShortcuts() { openSettings(tab: .shortcuts) }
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
