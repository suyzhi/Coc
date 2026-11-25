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
    private var closeWork: DispatchWorkItem?

    public var onOpenSettings: (() -> Void)?
    public var onOpenHistory: (() -> Void)?

    public var isVisible: Bool { panel?.isVisible ?? false }

    private var stageH: CGFloat { TranslateView.stageHorizontalInset }
    private var stageTop: CGFloat { TranslateView.stageTopInset }
    private var stageBottom: CGFloat { TranslateView.stageBottomInset }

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
        let cardWidth = max(380, AppSettings.shared.data.windowWidth)
        let panelWidth = cardWidth + stageH * 2
        // 纯透明无边框舞台面板（hasShadow = false）：
        // 1. 每个分体原生 .glassEffect 液态玻璃岛自行投射原生光学阴影，彻底消除 WindowServer 黑边；
        // 2. 四周留出透明舞台边距，让 3D 书页仰起透视（24°）与失焦模糊（10pt）完全不被窗口矩形裁切；
        // 3. 透明留白区域自动穿透点击，点在卡片外立即触发失焦关闭动画。
        let p = TranslatePanel(contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 320),
                               styleMask: [.nonactivatingPanel, .borderless, .resizable],
                               backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = false
        p.level = .floating
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.minSize = NSSize(width: 380 + stageH * 2, height: 180 + stageTop + stageBottom)
        p.delegate = self

        let root = TranslateView(vm: vm,
                                 onClose: { [weak self] in self?.close() },
                                 onOpenSettings: { [weak self] in self?.onOpenSettings?() },
                                 onOpenHistory: { [weak self] in self?.onOpenHistory?() })
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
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
        closeWork?.cancel()
        closeWork = nil
        installKeyMonitor()
        applyHeight(vm.contentHeight, animated: false)
        // 已可见且未在关闭中：仅置前并确保处于抬起正视态
        if panel.isVisible && !closing {
            panel.makeKeyAndOrderFront(nil)
            if !vm.presented {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                    vm.presented = true
                }
            }
            return
        }
        let wasVisible = panel.isVisible
        closing = false
        panel.alphaValue = 1
        if !wasVisible {
            // 先确保以桌面平放失焦态提交首帧，间隔一帧（16ms）再执行 3D 书页抬起动画，避免被 CA 合并跳过
            vm.presented = false
            panel.makeKeyAndOrderFront(nil)
            panel.layoutIfNeeded()
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            guard let self, !self.closing else { return }
            self.vm.presented = true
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
        closeWork?.cancel()
        // 反向书页放回桌面 + 失焦淡出动画，播完后再移出窗口
        withAnimation(.easeIn(duration: 0.24)) {
            vm.presented = false
        }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.closing else { return }
                self.closing = false
                self.panel.orderOut(nil)
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: work)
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
        let cardWidth = max(380, s.windowWidth)
        let width = cardWidth + stageH * 2
        let height = min(max(vm.contentHeight, 180 + stageTop + stageBottom), s.maxWindowHeight + stageTop + stageBottom)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let posSetting = mode == .input ? s.inputWindowPosition : s.windowPosition

        var visibleTopLeft: NSPoint
        switch posSetting {
        case .mouse:
            visibleTopLeft = NSPoint(x: mouse.x + 12, y: mouse.y - 12)
        case .center:
            visibleTopLeft = NSPoint(x: vf.midX - cardWidth / 2, y: vf.maxY - vf.height * 0.18)
        case .last:
            if let o = s.lastWindowOrigin, o.count == 2 {
                visibleTopLeft = NSPoint(x: o[0], y: o[1])
            } else {
                visibleTopLeft = NSPoint(x: vf.midX - cardWidth / 2, y: vf.maxY - vf.height * 0.18)
            }
        }
        let panelTopLeft = NSPoint(x: visibleTopLeft.x - stageH, y: visibleTopLeft.y + stageTop)
        var frame = NSRect(x: panelTopLeft.x, y: panelTopLeft.y - height, width: width, height: height)
        frame = clamp(frame, to: vf)
        panel.setFrame(frame, display: true)
    }

    private func clamp(_ f: NSRect, to vf: NSRect) -> NSRect {
        var r = f
        if r.maxX - stageH > vf.maxX { r.origin.x = vf.maxX - r.width + stageH - 4 }
        if r.minX + stageH < vf.minX { r.origin.x = vf.minX - stageH + 4 }
        if r.maxY - stageTop > vf.maxY { r.origin.y = vf.maxY - r.height + stageTop }
        if r.minY + stageBottom < vf.minY {
            // 下方空间不够：优先整体上移，仍不够则压缩高度
            r.origin.y = vf.minY - stageBottom + 4
            if r.maxY - stageTop > vf.maxY { r.size.height = vf.height + stageTop + stageBottom - 8 }
        }
        return r
    }

    /// 内容高度变化时调整窗口，保持窗口顶边不动。
    private func applyHeight(_ contentHeight: CGFloat, animated: Bool = true) {
        guard let panel, !isLiveResizing else { return }
        let maxH = AppSettings.shared.data.maxWindowHeight + stageTop + stageBottom
        let minH = 180 + stageTop + stageBottom
        let target = min(max(contentHeight, minH), maxH).rounded()
        var frame = panel.frame
        guard abs(frame.height - target) > 1 else { return }
        let top = frame.maxY
        frame.size.height = target
        frame.origin.y = top - target
        if let vf = panel.screen?.visibleFrame, frame.minY + stageBottom < vf.minY {
            // 窗口底部超出屏幕：向上挪
            frame.origin.y = vf.minY - stageBottom + 4
            if frame.maxY - stageTop > vf.maxY { frame.size.height = vf.maxY - frame.minY + stageTop }
        }
        if animated && panel.isVisible && !closing {
            // 内容变化（流式输出、折叠展开）时平滑调整高度
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true, animate: false)
        }
    }

    private func saveOrigin() {
        let f = panel.frame
        // 保存可见卡片左上角坐标，而非透明舞台外缘
        AppSettings.shared.data.lastWindowOrigin = [f.minX + stageH, f.maxY - stageTop]
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        guard AppSettings.shared.data.closeOnDeactivate, !vm.pinned else { return }
        // 打开菜单、弹出 Picker 时也会短暂失去 key，稍等再判断
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self, self.panel.isVisible, !self.panel.isKeyWindow, !self.vm.pinned else { return }
            self.close()
        }
    }

    public func windowWillStartLiveResize(_ notification: Notification) { isLiveResizing = true }

    public func windowDidEndLiveResize(_ notification: Notification) {
        isLiveResizing = false
        AppSettings.shared.data.windowWidth = max(380, panel.frame.width - stageH * 2)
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
        if event.keyCode == 48 && mods == .control {       // ⌃Tab 切换下一个服务标签
            vm.selectAdjacentService(delta: 1)
            return true
        }
        if event.keyCode == 48 && mods == [.control, .shift] { // ⌃⇧Tab 切换上一个服务标签
            vm.selectAdjacentService(delta: -1)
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
        if mods == [.command, .shift], key == "c" {
            vm.copyActiveResult()
            return true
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
        case "[": vm.selectAdjacentService(delta: -1)
        case "]": vm.selectAdjacentService(delta: 1)
        case "\\": AppSettings.shared.data.splitCompareMode.toggle()
        case ",": onOpenSettings?()
        case "y": onOpenHistory?()
        case "1", "2", "3", "4", "5", "6", "7", "8", "9":
            vm.copyResult(at: Int(key)! - 1)
        default: return false
        }
        return true
    }
}
