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

    override func resignKey() {
        if suppressResignKey || onShouldSuppressResignKey?() == true {
            return
        }
        super.resignKey()
    }
}

@MainActor
public final class TranslateWindowController: NSObject, NSWindowDelegate {
    public static let shared = TranslateWindowController()

    public let vm = TranslationViewModel()
    private var panel: TranslatePanel!
    private var keyMonitor: Any?
    private var menuObservers: [NSObjectProtocol] = []
    private var menuTracking = false
    private var resignCheckWork: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []
    private var previousApp: NSRunningApplication?
    private var isLiveResizing = false
    private var closing = false
    private var closeWork: DispatchWorkItem?

    public var onOpenSettings: (() -> Void)?
    public var onOpenHistory: (() -> Void)?

    public var isVisible: Bool { panel?.isVisible ?? false }

    private let stageInsets = StageInsets.translate

    private override init() {
        super.init()
        buildPanel()
        observeMenuTracking()
        vm.$contentHeight
            .removeDuplicates()
            .throttle(for: .milliseconds(30), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] h in self?.applyHeight(h) }
            .store(in: &cancellables)
    }

    private func observeMenuTracking() {
        let nc = NotificationCenter.default
        let begin = nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuTracking = true }
        }
        let end = nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuTracking = false }
        }
        menuObservers = [begin, end]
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

    private var hasOpenPopupMenu: Bool {
        menuTracking || NSApp.windows.contains {
            $0 !== panel && $0.isVisible && $0.level.rawValue >= NSWindow.Level.popUpMenu.rawValue
        }
    }

    private func buildPanel() {
        let panelWidth = PanelGeometry.panelWidth(for: AppSettings.shared.data.windowWidth, insets: stageInsets)
        // 纯透明无边框舞台面板（hasShadow = false）：
        // 1. 主面板原生 .glassEffect 液态玻璃自行投射光学阴影，彻底消除 WindowServer 黑边；
        // 2. 四周留出透明舞台边距，让 3D 书页仰起透视（24°）与失焦模糊（10pt）完全不被窗口矩形裁切；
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

    public func close() {
        guard panel.isVisible, !closing else { return }
        resignCheckWork?.cancel()
        resignCheckWork = nil
        vm.cancelAll()
        Speaker.shared.stop()
        saveOrigin()
        removeKeyMonitor()
        closing = true
        // 关闭动画全程保持液态玻璃激活态，不触发失焦发白，同时清除输入光标
        panel.suppressResignKey = true
        panel.makeFirstResponder(nil)
        closeWork?.cancel()
        // 反向书页放回桌面 + 失焦淡出动画，播完后再移出窗口
        withAnimation(.easeIn(duration: 0.24)) {
            vm.presented = false
        }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.closing else { return }
                self.closing = false
                self.panel.suppressResignKey = false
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

    private func present() {
        closeWork?.cancel()
        closeWork = nil
        resignCheckWork?.cancel()
        resignCheckWork = nil
        panel.suppressResignKey = false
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

    /// 拦截 `TranslatePanel.resignKey()`：
    /// - 点击卡片外部或关闭动画进行中：立即保持液态玻璃原色并 0 延迟启动关闭动画，彻底消除「先变白再关闭」。
    /// - 点击卡片内部菜单（语言/更多）：短检避免误关，同时防止打开菜单时窗口闪白。
    private func handlePanelResignKeyAttempt() -> Bool {
        if closing { return true }
        guard panel.isVisible else { return false }
        if hasOpenPopupMenu { return true }
        guard AppSettings.shared.data.closeOnDeactivate, !vm.pinned else { return false }

        let mouse = NSEvent.mouseLocation
        if !visibleCardFrame.contains(mouse) {
            close()
            return true
        }

        // 光标落在卡片内（可能是弹出菜单，也可能是 ⌘Tab 切应用）：先保色，60ms 后确认是否真的离开
        resignCheckWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible, !self.closing, !self.vm.pinned else { return }
                if self.hasOpenPopupMenu { return }
                self.close()
            }
        }
        resignCheckWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
        return true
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
        guard AppSettings.shared.data.closeOnDeactivate, !vm.pinned, !closing else { return }
        if hasOpenPopupMenu { return }
        close()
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

    // MARK: - 键盘监听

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
}
