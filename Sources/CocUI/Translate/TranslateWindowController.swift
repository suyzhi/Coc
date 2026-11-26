import AppKit
import SwiftUI
import Combine
import CocCore
import CocSystem

final class TranslatePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// 关闭动画期间或失焦待关闭瞬间抑制 AppKit `resignKey`，防止 macOS 26 液态玻璃切到失焦发白态。
    var onShouldSuppressResignKey: (() -> Bool)?
    var suppressResignKey = false
    /// 记录是否曾拦截过 `super.resignKey()`，避免 AppKit 与 WindowServer 的 key 状态失步。
    private(set) var hasSuppressedResignKey = false

    override func becomeKey() {
        hasSuppressedResignKey = false
        super.becomeKey()
    }

    override func resignKey() {
        if suppressResignKey || onShouldSuppressResignKey?() == true {
            hasSuppressedResignKey = true
            return
        }
        hasSuppressedResignKey = false
        super.resignKey()
    }

    /// 绕过拦截直接通知 AppKit 释放 key 状态，确保内部 `_keyWindow` 与 WindowServer 保持一致。
    func forceResignKey() {
        hasSuppressedResignKey = false
        guard isKeyWindow else { return }
        super.resignKey()
    }
}

@MainActor
public final class TranslateWindowController: NSObject, NSWindowDelegate {
    public static let shared = TranslateWindowController()

    public let vm = TranslationViewModel()
    private var panel: TranslatePanel!
    private var keyMonitor: Any?
    private var outsideClickMonitor: Any?
    private var appObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var menuTracking = false
    private var menuSentAction = false
    private var dismissAfterMenuTracking = false
    private var lastPopupMenuFrames: [NSRect] = []
    private var resignCheckWork: DispatchWorkItem?
    private var menuEndCheckWork: DispatchWorkItem?
    private var presentWork: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []
    private var previousApp: NSRunningApplication?
    private var isLiveResizing = false
    private var isSynchronizingKeyState = false
    private var closing = false
    private var closeWork: DispatchWorkItem?

    public var onOpenSettings: (() -> Void)?
    public var onOpenHistory: (() -> Void)?

    public var isVisible: Bool { panel?.isVisible ?? false }

    private let stageInsets = StageInsets.translate

    private override init() {
        super.init()
        buildPanel()
        observeActivationAndMenus()
        vm.$contentHeight
            .removeDuplicates()
            .throttle(for: .milliseconds(30), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] h in self?.applyHeight(h) }
            .store(in: &cancellables)
    }

    private func observeActivationAndMenus() {
        let nc = NotificationCenter.default
        let menuBegin = nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.menuTracking = true
                self.menuSentAction = false
                self.dismissAfterMenuTracking = false
                self.lastPopupMenuFrames = self.visiblePopupMenuWindows.map(\.frame)
                self.resignCheckWork?.cancel()
                self.resignCheckWork = nil
                self.menuEndCheckWork?.cancel()
                self.menuEndCheckWork = nil
                // 菜单窗口布局完成后补录其屏幕坐标，供菜单关闭时区分点击菜单项与点击外部应用
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.menuTracking else { return }
                    let frames = self.visiblePopupMenuWindows.map(\.frame)
                    if !frames.isEmpty {
                        self.lastPopupMenuFrames = frames
                    }
                }
            }
        }
        let menuWillSend = nc.addObserver(forName: NSMenu.willSendActionNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuSentAction = true }
        }
        let menuDidSend = nc.addObserver(forName: NSMenu.didSendActionNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuSentAction = true }
        }
        let menuEnd = nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleMenuDidEndTracking() }
        }
        let appResign = nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleAppDidResignActive() }
        }
        appObservers = [menuBegin, menuWillSend, menuDidSend, menuEnd, appResign]

        let ws = NSWorkspace.shared.notificationCenter
        let appActivate = ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let pid = app?.processIdentifier
            MainActor.assumeIsolated {
                if let pid {
                    self?.handleWorkspaceDidActivateApp(pid: pid)
                }
            }
        }
        workspaceObservers = [appActivate]
    }

    private var visibleCardFrame: NSRect {
        let f = panel.frame
        return NSRect(
            x: f.minX + stageInsets.horizontal,
            y: f.minY + stageInsets.bottom,
            width: max(0, f.width - stageInsets.horizontal * 2),
            height: max(0, f.height - stageInsets.top - stageInsets.bottom)
        )
    }

    private var visiblePopupMenuWindows: [NSWindow] {
        NSApp.windows.filter {
            PanelDismissPolicy.isPopupMenuWindow(PopupWindowDescriptor(window: $0, panel: panel))
        }
    }

    private var hasOpenPopupMenu: Bool {
        menuTracking || !visiblePopupMenuWindows.isEmpty
    }

    private var hasMarkedInputText: Bool {
        (panel.firstResponder as? NSTextInputClient)?.hasMarkedText() == true
    }

    private var otherAppWindowIsKey: Bool {
        guard let key = NSApp.keyWindow, key !== panel else { return false }
        return !PanelDismissPolicy.isPopupMenuWindow(PopupWindowDescriptor(window: key, panel: panel))
    }

    private func buildPanel() {
        let panelWidth = PanelGeometry.panelWidth(for: AppSettings.shared.data.windowWidth, insets: stageInsets)
        // 纯透明无边框舞台面板（hasShadow = false）：
        // 1. 主面板原生 .glassEffect 液态玻璃自行投射光学阴影，彻底消除 WindowServer 黑边；
        // 2. 四周留出透明舞台边距，让进场 3D 书页仰起透视（24°）与退场失焦模糊（18pt）完全不被窗口矩形裁切；
        // 3. 透明留白区域自动穿透点击，点在卡片外立即触发失焦关闭动画。
        let p = TranslatePanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 320),
            styleMask: [.nonactivatingPanel, .borderless, .resizable],
            backing: .buffered,
            defer: false
        )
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
        p.minSize = PanelGeometry.minPanelSize(insets: stageInsets)
        p.delegate = self
        p.onShouldSuppressResignKey = { [weak self] in
            self?.handlePanelResignKeyAttempt() ?? false
        }

        let root = TranslateView(
            vm: vm,
            onClose: { [weak self] in self?.close() },
            onOpenSettings: { [weak self] in self?.onOpenSettings?() },
            onOpenHistory: { [weak self] in self?.onOpenHistory?() }
        )
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        hosting.autoresizingMask = [.width, .height]
        p.contentView = hosting
        panel = p
    }

    // MARK: - 显示与关闭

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

    public func togglePin() { vm.pinned.toggle() }

    public func close(restoreFocus: Bool = true) {
        guard panel.isVisible, !closing else { return }
        resignCheckWork?.cancel()
        resignCheckWork = nil
        menuEndCheckWork?.cancel()
        menuEndCheckWork = nil
        presentWork?.cancel()
        presentWork = nil
        dismissAfterMenuTracking = false
        menuSentAction = false
        lastPopupMenuFrames = []
        vm.cancelAll()
        Speaker.shared.stop()
        saveOrigin()
        removeKeyMonitor()
        removeOutsideClickMonitor()
        closing = true
        // 关闭动画全程保持液态玻璃激活态，不触发失焦发白；同时穿透点击并清除输入光标
        panel.suppressResignKey = true
        panel.ignoresMouseEvents = true
        panel.makeFirstResponder(nil)
        closeWork?.cancel()
        // 退场：光学模糊并居中缓缓缩小消失，播完后再移出窗口并复位至进场预备态
        vm.presentationPhase = .dismissing
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.closing else { return }
                self.isSynchronizingKeyState = true
                self.panel.suppressResignKey = false
                self.panel.ignoresMouseEvents = false
                self.panel.orderOut(nil)
                self.panel.forceResignKey()
                self.isSynchronizingKeyState = false
                self.closing = false
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    self.vm.presentationPhase = .preparingEntry
                }
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + TranslatePanelMotion.exitCleanupDelay, execute: work)
        // 仅在主动关闭（Esc / ⌘W / 关闭按钮等）时归还焦点，避免点击外部其他应用时抢回旧应用焦点
        if restoreFocus {
            let otherVisible = NSApp.windows.contains { $0 !== panel && $0.isVisible && $0.canBecomeKey && !($0 is NSPanel) }
            if !otherVisible, NSApp.isActive {
                previousApp?.activate()
            }
        }
    }

    private func present() {
        closeWork?.cancel()
        closeWork = nil
        presentWork?.cancel()
        presentWork = nil
        resignCheckWork?.cancel()
        resignCheckWork = nil
        menuEndCheckWork?.cancel()
        menuEndCheckWork = nil
        dismissAfterMenuTracking = false
        menuSentAction = false
        lastPopupMenuFrames = []
        panel.suppressResignKey = false
        panel.ignoresMouseEvents = false
        installKeyMonitor()
        installOutsideClickMonitor()
        applyHeight(vm.contentHeight, animated: false)

        // 若此前拦截过 resignKey（如关闭动画中重新呼出或菜单跟踪后），先同步释放 AppKit 内部 key 状态，
        // 避免 makeKey() 短路导致 WindowServer 未真正把焦点交给浮窗。
        if panel.hasSuppressedResignKey {
            synchronizePanelResignKey()
        }

        // 已可见且未在关闭中：仅置前并确保处于正常展示态
        if panel.isVisible && !closing {
            bringPanelToFrontAndFocus()
            if vm.presentationPhase != .presented {
                vm.presentationPhase = .presented
            }
            return
        }
        let wasVisible = panel.isVisible
        closing = false
        panel.alphaValue = 1
        if !wasVisible {
            // 先确保以桌面平放失焦态无动画提交首帧，间隔一帧（16ms）再执行 3D 书页抬起动画，避免被 CA 合并跳过
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                vm.presentationPhase = .preparingEntry
            }
            bringPanelToFrontAndFocus()
            panel.layoutIfNeeded()
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !self.closing else { return }
                    self.vm.presentationPhase = .presented
                }
            }
            presentWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: work)
        } else {
            // 退场途中被重新唤起：直接从当前模糊缩小态平滑回弹至清晰正视态
            bringPanelToFrontAndFocus()
            vm.presentationPhase = .presented
        }
    }

    private func bringPanelToFrontAndFocus() {
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    private func synchronizePanelResignKey() {
        isSynchronizingKeyState = true
        panel.suppressResignKey = false
        panel.forceResignKey()
        isSynchronizingKeyState = false
    }

    /// 拦截 `TranslatePanel.resignKey()`：
    /// - 点击卡片外部或切到本应用其他窗口：保持液态玻璃原色并 0 延迟启动关闭动画，彻底消除「先变白再关闭」。
    /// - 点击卡片内部菜单（语言下拉/右键菜单）：短检避免误关，同时防止打开菜单时窗口闪白。
    private func handlePanelResignKeyAttempt() -> Bool {
        let action = PanelDismissPolicy.resignKeyAction(
            isSynchronizingKeyState: isSynchronizingKeyState,
            closing: closing,
            isVisible: panel.isVisible,
            closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
            isPinned: vm.pinned,
            hasOpenPopupMenu: hasOpenPopupMenu,
            otherAppWindowIsKey: otherAppWindowIsKey,
            mouseInVisibleCard: visibleCardFrame.contains(NSEvent.mouseLocation)
        )
        switch action {
        case .passThrough:
            return false
        case .suppressOnly:
            return true
        case .suppressAndCloseImmediately:
            close(restoreFocus: false)
            return true
        case .suppressAndDeferCheck:
            resignCheckWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard PanelDismissPolicy.shouldAutoClose(
                        isVisible: self.panel.isVisible,
                        closing: self.closing,
                        closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
                        isPinned: self.vm.pinned
                    ) else { return }
                    if self.hasOpenPopupMenu { return }
                    self.close(restoreFocus: false)
                }
            }
            resignCheckWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
            return true
        }
    }

    private func handleGlobalMouseDown() {
        let mouse = NSEvent.mouseLocation
        let activeMenuFrames = visiblePopupMenuWindows.map(\.frame)
        if !activeMenuFrames.isEmpty {
            lastPopupMenuFrames = activeMenuFrames
        }
        let clickInsideMenu = (activeMenuFrames.isEmpty ? lastPopupMenuFrames : activeMenuFrames)
            .contains { $0.contains(mouse) }
        let action = PanelDismissPolicy.globalMouseDownAction(
            isVisible: panel.isVisible,
            closing: closing,
            closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
            isPinned: vm.pinned,
            hasMarkedText: hasMarkedInputText,
            hasOpenPopupMenu: hasOpenPopupMenu,
            clickInsidePopupMenu: clickInsideMenu
        )
        switch action {
        case .ignore:
            break
        case .closeImmediately:
            close(restoreFocus: false)
        case .deferUntilMenuEnds:
            dismissAfterMenuTracking = true
        }
    }

    private func handleWorkspaceDidActivateApp(pid: pid_t) {
        guard PanelDismissPolicy.shouldCloseOnAppActivation(
            activatedPID: pid,
            ownPID: ProcessInfo.processInfo.processIdentifier,
            isVisible: panel.isVisible,
            closing: closing,
            closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
            isPinned: vm.pinned
        ) else { return }
        close(restoreFocus: false)
    }

    private func handleAppDidResignActive() {
        guard PanelDismissPolicy.shouldAutoClose(
            isVisible: panel.isVisible,
            closing: closing,
            closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
            isPinned: vm.pinned
        ) else { return }
        if hasOpenPopupMenu {
            dismissAfterMenuTracking = true
            return
        }
        close(restoreFocus: false)
    }

    private func handleMenuDidEndTracking() {
        let activeMenuFrames = visiblePopupMenuWindows.map(\.frame)
        if !activeMenuFrames.isEmpty {
            lastPopupMenuFrames = activeMenuFrames
        }
        menuTracking = false
        let endedByKeyboard = NSApp.currentEvent?.type == .keyDown
        let endMouse = NSEvent.mouseLocation
        let mouseInLastMenu = lastPopupMenuFrames.contains { $0.contains(endMouse) }
        menuEndCheckWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let action = PanelDismissPolicy.postMenuAction(
                    isVisible: self.panel.isVisible,
                    closing: self.closing,
                    closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
                    isPinned: self.vm.pinned,
                    hasOpenPopupMenu: self.hasOpenPopupMenu,
                    dismissRequested: self.dismissAfterMenuTracking,
                    menuSentAction: self.menuSentAction,
                    endedByKeyboard: endedByKeyboard,
                    mouseInVisibleCard: self.visibleCardFrame.contains(NSEvent.mouseLocation),
                    mouseInPopupMenu: mouseInLastMenu,
                    needsKeyRestore: self.panel.hasSuppressedResignKey || !self.panel.isKeyWindow
                )
                self.dismissAfterMenuTracking = false
                self.menuSentAction = false
                self.lastPopupMenuFrames = []
                switch action {
                case .ignore:
                    break
                case .close:
                    self.close(restoreFocus: false)
                case .restorePanelKey:
                    if self.panel.hasSuppressedResignKey {
                        self.synchronizePanelResignKey()
                    }
                    self.bringPanelToFrontAndFocus()
                }
            }
        }
        menuEndCheckWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: work)
    }

    private func rememberPreviousApp() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }
    }

    // MARK: - 定位与尺寸

    private func position(for mode: TranslateMode) {
        let s = AppSettings.shared.data
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let frame = PanelGeometry.initialFrame(
            cardWidth: s.windowWidth,
            contentHeight: vm.contentHeight,
            maxWindowHeight: s.maxWindowHeight,
            position: mode == .input ? s.inputWindowPosition : s.windowPosition,
            mouseLocation: mouse,
            visibleFrame: screen.visibleFrame,
            lastOrigin: s.lastWindowOrigin,
            insets: stageInsets
        )
        panel.setFrame(frame, display: true)
    }

    /// 内容高度变化时调整窗口，保持窗口顶边不动。
    private func applyHeight(_ contentHeight: CGFloat, animated: Bool = true) {
        guard let panel, !isLiveResizing else { return }
        guard let frame = PanelGeometry.resizedFrame(
            currentFrame: panel.frame,
            contentHeight: contentHeight,
            maxWindowHeight: AppSettings.shared.data.maxWindowHeight,
            visibleFrame: panel.screen?.visibleFrame,
            insets: stageInsets
        ) else { return }

        if animated && panel.isVisible && !closing {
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
        // 保存可见卡片左上角坐标，而非透明舞台外缘
        AppSettings.shared.data.lastWindowOrigin = PanelGeometry.visibleOrigin(of: panel.frame, insets: stageInsets)
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        guard !isSynchronizingKeyState else { return }
        guard PanelDismissPolicy.shouldAutoClose(
            isVisible: panel.isVisible,
            closing: closing,
            closeOnDeactivate: AppSettings.shared.data.closeOnDeactivate,
            isPinned: vm.pinned
        ) else { return }
        if hasOpenPopupMenu { return }
        close(restoreFocus: false)
    }

    public func windowWillStartLiveResize(_ notification: Notification) { isLiveResizing = true }

    public func windowDidEndLiveResize(_ notification: Notification) {
        isLiveResizing = false
        AppSettings.shared.data.windowWidth = PanelGeometry.cardWidth(from: panel.frame.width, insets: stageInsets)
        applyHeight(vm.contentHeight)
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        close()
        return false
    }

    // MARK: - 键盘与外部点击监听

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            let handled = TranslateKeyRouter.handle(
                event,
                panel: self.panel,
                vm: self.vm,
                onClose: { [weak self] in self?.close() },
                onOpenSettings: { [weak self] in self?.onOpenSettings?() },
                onOpenHistory: { [weak self] in self?.onOpenHistory?() }
            )
            return handled ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
    }

    private func installOutsideClickMonitor() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleGlobalMouseDown()
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m) }
        outsideClickMonitor = nil
    }
}
