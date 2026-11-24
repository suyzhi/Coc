import AppKit
import SwiftUI
import Combine
import CocCore
import CocSystem

final class TranslatePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
public final class TranslateWindowController: NSObject, NSWindowDelegate {
    public static let shared = TranslateWindowController()

    public let vm = TranslationViewModel()
    private var panel: TranslatePanel!
    private var keyMonitor: Any?
    private var cancellables: Set<AnyCancellable> = []
    private var previousApp: NSRunningApplication?
    private var isLiveResizing = false
    private var closing = false

    public var onOpenSettings: (() -> Void)?
    public var onOpenHistory: (() -> Void)?

    public var isVisible: Bool { panel?.isVisible ?? false }

    private override init() {
        super.init()
        buildPanel()
        vm.$contentHeight
            .removeDuplicates()
            .throttle(for: .milliseconds(30), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] h in self?.applyHeight(h) }
            .store(in: &cancellables)
    }

    private func buildPanel() {
        let width = AppSettings.shared.data.windowWidth
        let p = TranslatePanel(contentRect: NSRect(x: 0, y: 0, width: width, height: 220),
                               styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = false
        p.standardWindowButton(.closeButton)?.isHidden = true
        p.standardWindowButton(.miniaturizeButton)?.isHidden = true
        p.standardWindowButton(.zoomButton)?.isHidden = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.minSize = NSSize(width: 320, height: 120)
        p.delegate = self

        let root = TranslateView(vm: vm,
                                 onClose: { [weak self] in self?.close() },
                                 onOpenSettings: { [weak self] in self?.onOpenSettings?() },
                                 onOpenHistory: { [weak self] in self?.onOpenHistory?() })
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        p.contentView = hosting
        panel = p
    }

    // MARK: - 显示

    public func show(text: String, mode: TranslateMode, translate: Bool = true, hint: String? = nil) {
        rememberPreviousApp()
        let wasVisible = panel.isVisible
        vm.load(text: text, mode: mode, translateNow: translate)
        vm.hint = hint
        if !(wasVisible && vm.pinned) {
            position(for: mode)
        }
        present()
        vm.focusSelectAll = mode == .input
        vm.focusToken += 1
    }

    /// 仅打开窗口（输入翻译），可选择保留上次的内容。
    public func showInput() {
        rememberPreviousApp()
        let keep = AppSettings.shared.data.keepInputOnReopen
        if !keep {
            vm.load(text: "", mode: .input, translateNow: false)
        } else {
            vm.mode = .input
        }
        if !(panel.isVisible && vm.pinned) { position(for: .input) }
        present()
        vm.focusSelectAll = true
        vm.focusToken += 1
    }

    /// 截图 / OCR 进行中时先展示“识别中”状态。
    public func setBusy(_ busy: Bool) { vm.busy = busy }

    private func present() {
        installKeyMonitor()
        applyHeight(vm.contentHeight, animated: false)
        // 非激活面板：无需激活本应用即可成为 key window 接收输入，原应用保持前台
        guard !panel.isVisible || closing else {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        closing = false
        // 出现动画：淡入 + 自上而下轻微滑入
        let final = panel.frame
        panel.alphaValue = 0
        panel.setFrame(final.offsetBy(dx: 0, dy: 10), display: false)
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(final, display: true)
        }
    }

    private func rememberPreviousApp() {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }
    }

    public func close() {
        guard panel.isVisible, !closing else { return }
        vm.cancelAll()
        Speaker.shared.stop()
        saveOrigin()
        removeKeyMonitor()
        closing = true
        // 消失动画：快速淡出后再移除窗口；若淡出期间又被唤起则放弃移除
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.13
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.closing else { return }
                self.closing = false
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
            }
        })
        // 把焦点还给之前的应用（没有其他可见窗口时）
        let otherVisible = NSApp.windows.contains { $0 !== panel && $0.isVisible && $0.canBecomeKey && !($0 is NSPanel) }
        if !otherVisible, NSApp.isActive {
            previousApp?.activate()
        }
    }

    public func togglePin() { vm.pinned.toggle() }

    // MARK: - 定位与尺寸

    private func position(for mode: TranslateMode) {
        let s = AppSettings.shared.data
        let width = max(320, s.windowWidth)
        let height = min(max(vm.contentHeight, 120), s.maxWindowHeight)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let posSetting = mode == .input ? s.inputWindowPosition : s.windowPosition

        var topLeft: NSPoint
        switch posSetting {
        case .mouse:
            topLeft = NSPoint(x: mouse.x + 12, y: mouse.y - 12)
        case .center:
            topLeft = NSPoint(x: vf.midX - width / 2, y: vf.maxY - vf.height * 0.18)
        case .last:
            if let o = s.lastWindowOrigin, o.count == 2 {
                topLeft = NSPoint(x: o[0], y: o[1])
            } else {
                topLeft = NSPoint(x: vf.midX - width / 2, y: vf.maxY - vf.height * 0.18)
            }
        }
        var frame = NSRect(x: topLeft.x, y: topLeft.y - height, width: width, height: height)
        frame = clamp(frame, to: vf)
        panel.setFrame(frame, display: true)
    }

    private func clamp(_ f: NSRect, to vf: NSRect) -> NSRect {
        var r = f
        if r.maxX > vf.maxX { r.origin.x = vf.maxX - r.width - 4 }
        if r.minX < vf.minX { r.origin.x = vf.minX + 4 }
        if r.maxY > vf.maxY { r.origin.y = vf.maxY - r.height }
        if r.minY < vf.minY {
            // 下方空间不够：优先整体上移，仍不够则压缩高度
            r.origin.y = vf.minY + 4
            if r.maxY > vf.maxY { r.size.height = vf.height - 8 }
        }
        return r
    }

    /// 内容高度变化时调整窗口，保持窗口顶边不动。
    private func applyHeight(_ contentHeight: CGFloat, animated: Bool = true) {
        guard let panel, !isLiveResizing else { return }
        let maxH = AppSettings.shared.data.maxWindowHeight
        let target = min(max(contentHeight, 110), maxH).rounded()
        var frame = panel.frame
        guard abs(frame.height - target) > 1 else { return }
        let top = frame.maxY
        frame.size.height = target
        frame.origin.y = top - target
        if let vf = panel.screen?.visibleFrame, frame.minY < vf.minY {
            // 窗口底部超出屏幕：向上挪
            frame.origin.y = vf.minY + 4
            if frame.maxY > vf.maxY { frame.size.height = vf.maxY - frame.minY }
        }
        if animated && panel.isVisible && !closing {
            // 内容变化（流式输出、折叠展开）时平滑调整高度
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true, animate: false)
        }
    }

    private func saveOrigin() {
        let f = panel.frame
        AppSettings.shared.data.lastWindowOrigin = [f.minX, f.maxY]
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        guard AppSettings.shared.data.closeOnDeactivate, !vm.pinned else { return }
        // 打开菜单、弹出 Picker 时也会短暂失去 key，稍等再判断
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.panel.isVisible, !self.panel.isKeyWindow, !self.vm.pinned else { return }
            self.close()
        }
    }

    public func windowWillStartLiveResize(_ notification: Notification) { isLiveResizing = true }

    public func windowDidEndLiveResize(_ notification: Notification) {
        isLiveResizing = false
        AppSettings.shared.data.windowWidth = panel.frame.width
        applyHeight(vm.contentHeight)
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }

    // MARK: - 键盘快捷键

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            return self.handleKey(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.keyCode == 53 && mods.isEmpty {           // Esc
            if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
            if Speaker.shared.speakingID != nil { Speaker.shared.stop(); return true }
            close()
            return true
        }
        // 面板不激活应用时，编辑类快捷键直接发给第一响应者，不依赖主菜单
        let editActions: [String: Selector] = [
            "c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)),
            "a": #selector(NSText.selectAll(_:)), "z": Selector(("undo:")),
        ]
        if mods == [.command, .shift], key == "z" {
            return NSApp.sendAction(Selector(("redo:")), to: nil, from: panel)
        }
        guard mods == .command else { return false }
        if let sel = editActions[key] {
            return NSApp.sendAction(sel, to: nil, from: panel)
        }
        switch key {
        case "w": close()
        case "p": vm.pinned.toggle()
        case "r": vm.retryAll()
        case "s": vm.toggleFavorite()
        case "k": vm.clearInput()
        case "l": vm.focusSelectAll = true; vm.focusToken += 1
        case ",": onOpenSettings?()
        case "y": onOpenHistory?()
        case "1", "2", "3", "4", "5", "6", "7", "8", "9":
            vm.copyResult(at: Int(key)! - 1)
        default: return false
        }
        return true
    }
}
