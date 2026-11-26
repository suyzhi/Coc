import AppKit
import Foundation
import Testing
import CocCore
import CocServices
@testable import CocUI

private struct StubClient: TranslationClient {
    let handler: @Sendable (ServiceConfig, TranslateRequest) -> [Result<TranslationEvent, Error>]

    func stream(_ config: ServiceConfig, _ req: TranslateRequest) -> AsyncThrowingStream<TranslationEvent, Error> {
        let items = handler(config, req)
        return AsyncThrowingStream { cont in
            for item in items {
                switch item {
                case .success(let ev): cont.yield(ev)
                case .failure(let err): cont.finish(throwing: err); return
                }
            }
            cont.finish()
        }
    }
}

@Suite("CocUI 模块测试", .serialized)
struct UITests {
    @Test("面板几何计算：居中定位、边界约束与顶边锚定缩放")
    func panelGeometryCalculations() throws {
        let insets = StageInsets.translate
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)

        let centered = PanelGeometry.initialFrame(
            cardWidth: 520,
            contentHeight: 300,
            maxWindowHeight: 680,
            position: .center,
            mouseLocation: .zero,
            visibleFrame: screen,
            lastOrigin: nil,
            insets: insets
        )
        #expect(centered.width == 520 + insets.horizontal * 2)
        #expect(PanelGeometry.cardWidth(from: centered.width, insets: insets) == 520)

        let savedOrigin = PanelGeometry.visibleOrigin(of: centered, insets: insets)
        let restored = PanelGeometry.initialFrame(
            cardWidth: 520,
            contentHeight: 300,
            maxWindowHeight: 680,
            position: .last,
            mouseLocation: .zero,
            visibleFrame: screen,
            lastOrigin: savedOrigin,
            insets: insets
        )
        #expect(abs(restored.minX - centered.minX) < 0.5)
        #expect(abs(restored.maxY - centered.maxY) < 0.5)

        // 鼠标靠近右下角时，可见卡片不能超出屏幕右边界和底边界
        let clamped = PanelGeometry.initialFrame(
            cardWidth: 520,
            contentHeight: 360,
            maxWindowHeight: 680,
            position: .mouse,
            mouseLocation: NSPoint(x: 1400, y: 80),
            visibleFrame: screen,
            lastOrigin: nil,
            insets: insets
        )
        #expect(clamped.maxX - insets.horizontal <= screen.maxX)
        #expect(clamped.minY + insets.bottom >= screen.minY)

        // 内容变高时顶边保持不动
        let resized = try #require(PanelGeometry.resizedFrame(
            currentFrame: centered,
            contentHeight: 420,
            maxWindowHeight: 680,
            visibleFrame: screen,
            insets: insets
        ))
        #expect(abs(resized.maxY - centered.maxY) < 0.5)
        #expect(resized.height == 420)

        // 高度变化小于等于 1pt 时不触发调整
        #expect(PanelGeometry.resizedFrame(
            currentFrame: resized,
            contentHeight: 420.4,
            maxWindowHeight: 680,
            visibleFrame: screen,
            insets: insets
        ) == nil)
    }

    @Test("面板本地快捷键解析")
    func keyRouterResolution() {
        #expect(TranslateKeyRouter.resolve(keyCode: 53, key: "", modifiers: []) == .escape)
        #expect(TranslateKeyRouter.resolve(keyCode: 48, key: "\t", modifiers: .control) == .selectAdjacentService(1))
        #expect(TranslateKeyRouter.resolve(keyCode: 48, key: "\t", modifiers: [.control, .shift]) == .selectAdjacentService(-1))
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "c", modifiers: [.command, .shift]) == .copyActiveResult)
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "z", modifiers: [.command, .shift]) == .redo)
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "c", modifiers: .command) == .editAction("c"))
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "p", modifiers: .command) == .togglePin)
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "\\", modifiers: .command) == .toggleSplitCompare)
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "[", modifiers: .command) == .selectAdjacentService(-1))
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "]", modifiers: .command) == .selectAdjacentService(1))
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "3", modifiers: .command) == .copyResult(2))
        #expect(TranslateKeyRouter.resolve(keyCode: 0, key: "a", modifiers: []) == nil)
    }

    @Test("TranslationViewModel：并行翻译、按需服务、自动复制与收藏")
    @MainActor
    func translationViewModelWorkflow() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("coc-test-vm-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let settings = AppSettings(storageURL: dir.appendingPathComponent("settings.json"))
        var autoSvc = ServiceConfig.makeDefault(.google)
        autoSvc.name = "Google"
        autoSvc.enabled = true

        var manualSvc = ServiceConfig.makeDefault(.openai)
        manualSvc.name = "DeepSeek · 解释"
        manualSvc.enabled = true
        manualSvc.manualTrigger = true

        settings.data.services = [autoSvc, manualSvc]
        settings.data.autoCopyFirstResult = true
        settings.data.historyEnabled = true

        let history = HistoryStore(storageURL: dir.appendingPathComponent("history.json"))
        var copiedTexts: [String] = []
        var toasts: [String] = []

        let client = StubClient { cfg, _ in
            if cfg.type == .google {
                return [.success(.full("  你好  "))]
            }
            return [
                .success(.reasoning("正在思考词义")),
                .success(.delta("常用问候语")),
            ]
        }

        let vm = TranslationViewModel(
            settingsStore: settings,
            historyStore: history,
            translator: client,
            copyToClipboard: { copiedTexts.append($0) },
            showToast: { msg, _ in toasts.append(msg) }
        )

        #expect(vm.results.count == 2)
        #expect(vm.activeResult?.id == autoSvc.id)

        vm.load(text: "hello", mode: .selection, translateNow: true)
        try await Task.sleep(nanoseconds: 50_000_000)

        let first = vm.results[0]
        let second = vm.results[1]
        #expect(first.started == true)
        #expect(first.loading == false)
        #expect(first.text == "你好")
        #expect(second.started == false)
        #expect(copiedTexts == ["你好"])
        #expect(history.items.count == 1)

        // 切换到按需服务时自动触发请求
        vm.selectService(second)
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(second.started == true)
        #expect(second.reasoning == "正在思考词义")
        #expect(second.text == "常用问候语")
        #expect(history.items.first?.results.count == 2)

        // 收藏与清空输入
        vm.toggleFavorite()
        #expect(vm.favorite == true)
        #expect(history.items.first?.favorite == true)
        #expect(toasts.last == "已收藏")

        vm.clearInput()
        #expect(vm.input.isEmpty)
        #expect(vm.lastRequest == nil)
        #expect(first.text.isEmpty)

        // 显隐阶段状态与只读 presented 保持同步
        #expect(vm.presentationPhase == .preparingEntry)
        #expect(vm.presented == false)
        vm.presentationPhase = .presented
        #expect(vm.presented == true)
        vm.presentationPhase = .dismissing
        #expect(vm.presented == false)
    }

    @Test("RichText Markdown 标题与列表预处理")
    func richTextMarkdownParsing() throws {
        let parsed = try #require(RichText.parse("## 标题\n- 第一项\n* 第二项"))
        let plain = String(parsed.characters)
        #expect(plain.contains("标题"))
        #expect(plain.contains("• 第一项"))
        #expect(plain.contains("• 第二项"))
    }

    @Test("面板弹窗识别：仅匹配真实弹出菜单，排除 Tooltip、Toast 与拖拽层")
    func popupMenuWindowDetection() {
        let realMenu = PopupWindowDescriptor(
            isSameAsPanel: false,
            isVisible: true,
            level: PanelDismissPolicy.popUpMenuLevel,
            ignoresMouseEvents: false,
            className: "NSContextMenuWindow"
        )
        #expect(PanelDismissPolicy.isPopupMenuWindow(realMenu) == true)

        // Tooltip 位于 kCGHelpWindowLevel (200) 且 ignoresMouseEvents = true，绝不能误判为菜单
        let tooltip = PopupWindowDescriptor(
            isSameAsPanel: false,
            isVisible: true,
            level: PanelDismissPolicy.helpWindowLevel,
            ignoresMouseEvents: true,
            className: "NSToolTipPanel"
        )
        #expect(PanelDismissPolicy.isPopupMenuWindow(tooltip) == false)

        // 即使 tooltip 类名落在 popUpMenu 层级也不应误判
        let lowLevelTooltip = PopupWindowDescriptor(
            isSameAsPanel: false,
            isVisible: true,
            level: PanelDismissPolicy.popUpMenuLevel,
            ignoresMouseEvents: false,
            className: "_NSToolTipWindow"
        )
        #expect(PanelDismissPolicy.isPopupMenuWindow(lowLevelTooltip) == false)

        // Toast（statusBar 层级且忽略鼠标事件）不应误判
        let toast = PopupWindowDescriptor(
            isSameAsPanel: false,
            isVisible: true,
            level: NSWindow.Level.statusBar.rawValue,
            ignoresMouseEvents: true,
            className: "NSPanel"
        )
        #expect(PanelDismissPolicy.isPopupMenuWindow(toast) == false)

        // 拖拽层（500）或面板自身均不应误判
        let dragWindow = PopupWindowDescriptor(
            isSameAsPanel: false,
            isVisible: true,
            level: Int(CGWindowLevelForKey(.draggingWindow)),
            ignoresMouseEvents: false,
            className: "NSDragWindow"
        )
        #expect(PanelDismissPolicy.isPopupMenuWindow(dragWindow) == false)

        let selfPanel = PopupWindowDescriptor(
            isSameAsPanel: true,
            isVisible: true,
            level: PanelDismissPolicy.popUpMenuLevel,
            ignoresMouseEvents: false,
            className: "TranslatePanel"
        )
        #expect(PanelDismissPolicy.isPopupMenuWindow(selfPanel) == false)
    }

    @Test("面板失焦与外部点击决策：覆盖点击其他应用、切应用、钉住、输入法与菜单收起")
    func panelDismissPolicyDecisions() {
        // 同步释放 key 状态（如 orderOut / 重新 present）必须放行 super.resignKey()
        #expect(PanelDismissPolicy.resignKeyAction(
            isSynchronizingKeyState: true,
            closing: true,
            isVisible: true,
            closeOnDeactivate: true,
            isPinned: false,
            hasOpenPopupMenu: false,
            otherAppWindowIsKey: false,
            mouseInVisibleCard: false
        ) == .passThrough)

        // 光标在卡片外失焦 -> 防闪白并立即关闭
        #expect(PanelDismissPolicy.resignKeyAction(
            isSynchronizingKeyState: false,
            closing: false,
            isVisible: true,
            closeOnDeactivate: true,
            isPinned: false,
            hasOpenPopupMenu: false,
            otherAppWindowIsKey: false,
            mouseInVisibleCard: false
        ) == .suppressAndCloseImmediately)

        // 光标在卡片内但本应用设置窗口成为 key -> 立即关闭
        #expect(PanelDismissPolicy.resignKeyAction(
            isSynchronizingKeyState: false,
            closing: false,
            isVisible: true,
            closeOnDeactivate: true,
            isPinned: false,
            hasOpenPopupMenu: false,
            otherAppWindowIsKey: true,
            mouseInVisibleCard: true
        ) == .suppressAndCloseImmediately)

        // 钉住窗口时不自动关闭，且放行 super.resignKey()
        #expect(PanelDismissPolicy.resignKeyAction(
            isSynchronizingKeyState: false,
            closing: false,
            isVisible: true,
            closeOnDeactivate: true,
            isPinned: true,
            hasOpenPopupMenu: false,
            otherAppWindowIsKey: false,
            mouseInVisibleCard: false
        ) == .passThrough)

        // 外部进程鼠标点击（即使面板未持有 WindowServer key，或点击的仍是原前台应用）立即关闭
        #expect(PanelDismissPolicy.globalMouseDownAction(
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false,
            hasMarkedText: false,
            hasOpenPopupMenu: false,
            clickInsidePopupMenu: false
        ) == .closeImmediately)

        // 中文输入法候选框点击（存在 markedText）：不由此处误关
        #expect(PanelDismissPolicy.globalMouseDownAction(
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false,
            hasMarkedText: true,
            hasOpenPopupMenu: false,
            clickInsidePopupMenu: false
        ) == .ignore)

        // 菜单打开期间点击外部应用：标记菜单结束后立即关闭
        #expect(PanelDismissPolicy.globalMouseDownAction(
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false,
            hasMarkedText: false,
            hasOpenPopupMenu: true,
            clickInsidePopupMenu: false
        ) == .deferUntilMenuEnds)

        // 切换到其他应用 PID 时立即关闭；切回本应用自身时不触发
        #expect(PanelDismissPolicy.shouldCloseOnAppActivation(
            activatedPID: 200,
            ownPID: 100,
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false
        ) == true)
        #expect(PanelDismissPolicy.shouldCloseOnAppActivation(
            activatedPID: 100,
            ownPID: 100,
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false
        ) == false)

        // 菜单结束：用户点菜单外其他应用取消菜单 -> 关闭面板
        #expect(PanelDismissPolicy.postMenuAction(
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false,
            hasOpenPopupMenu: false,
            dismissRequested: false,
            menuSentAction: false,
            endedByKeyboard: false,
            mouseInVisibleCard: false,
            mouseInPopupMenu: false,
            needsKeyRestore: true
        ) == .close)

        // 菜单结束：用户选择了菜单项 -> 保持打开并恢复面板 key 状态
        #expect(PanelDismissPolicy.postMenuAction(
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false,
            hasOpenPopupMenu: false,
            dismissRequested: false,
            menuSentAction: true,
            endedByKeyboard: false,
            mouseInVisibleCard: false,
            mouseInPopupMenu: true,
            needsKeyRestore: true
        ) == .restorePanelKey)

        // 菜单结束：按 Esc 取消菜单 -> 保持打开并恢复面板 key 状态
        #expect(PanelDismissPolicy.postMenuAction(
            isVisible: true,
            closing: false,
            closeOnDeactivate: true,
            isPinned: false,
            hasOpenPopupMenu: false,
            dismissRequested: false,
            menuSentAction: false,
            endedByKeyboard: true,
            mouseInVisibleCard: false,
            mouseInPopupMenu: false,
            needsKeyRestore: true
        ) == .restorePanelKey)
    }

    @Test("TranslatePanel 抑制 resignKey 后可通过 forceResignKey 恢复 AppKit key 状态同步")
    @MainActor
    func translatePanelResignKeySync() {
        _ = NSApplication.shared
        let panel = TranslatePanel(
            contentRect: NSRect(x: 100, y: 100, width: 320, height: 220),
            styleMask: [.nonactivatingPanel, .borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        defer { panel.orderOut(nil) }

        panel.orderFrontRegardless()
        panel.makeKey()
        #expect(panel.isKeyWindow == true)
        #expect(panel.hasSuppressedResignKey == false)

        // 模拟关闭动画或弹窗期间拦截 resignKey：窗口在 AppKit 仍保持 key 外观，但标记已失步
        panel.suppressResignKey = true
        panel.resignKey()
        #expect(panel.isKeyWindow == true)
        #expect(panel.hasSuppressedResignKey == true)

        // 同步释放 key 状态后，重新 makeKey 可以真正再次触发 becomeKey
        panel.suppressResignKey = false
        panel.forceResignKey()
        #expect(panel.isKeyWindow == false)
        #expect(panel.hasSuppressedResignKey == false)

        panel.makeKey()
        #expect(panel.isKeyWindow == true)
        #expect(panel.hasSuppressedResignKey == false)
    }
}
