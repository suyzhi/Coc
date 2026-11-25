import AppKit
import Foundation
import Testing
import CocCore
import CocServices
import CocUI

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

@Suite("CocUI 模块测试")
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
    }

    @Test("RichText Markdown 标题与列表预处理")
    func richTextMarkdownParsing() throws {
        let parsed = try #require(RichText.parse("## 标题\n- 第一项\n* 第二项"))
        let plain = String(parsed.characters)
        #expect(plain.contains("标题"))
        #expect(plain.contains("• 第一项"))
        #expect(plain.contains("• 第二项"))
    }
}
