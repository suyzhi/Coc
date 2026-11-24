import SwiftUI
import AppKit

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general, shortcuts, services, advanced
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .general: return "通用"
        case .shortcuts: return "快捷键"
        case .services: return "服务"
        case .advanced: return "高级"
        }
    }

    public var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .shortcuts: return "command"
        case .services: return "sparkles"
        case .advanced: return "slider.horizontal.3"
        }
    }

    /// 每个标签页的固定尺寸，切换时窗口以动画过渡
    public var size: CGSize {
        switch self {
        case .general: return CGSize(width: 560, height: 600)
        case .shortcuts: return CGSize(width: 560, height: 560)
        case .services: return CGSize(width: 780, height: 600)
        case .advanced: return CGSize(width: 560, height: 620)
        }
    }

    @MainActor @ViewBuilder
    func makeView(onOpenHistory: @escaping () -> Void, onOpenWelcome: @escaping () -> Void) -> some View {
        switch self {
        case .general: GeneralSettings()
        case .shortcuts: ShortcutSettings()
        case .services: ServiceSettings()
        case .advanced: AdvancedSettings(onOpenHistory: onOpenHistory, onOpenWelcome: onOpenWelcome)
        }
    }
}

/// 系统偏好设置风格的窗口：顶部工具栏图标切换，切换时窗口尺寸平滑过渡。
@MainActor
public final class SettingsTabController: NSTabViewController {
    private let onOpenHistory: () -> Void
    private let onOpenWelcome: () -> Void

    public init(onOpenHistory: @escaping () -> Void = {}, onOpenWelcome: @escaping () -> Void = {}) {
        self.onOpenHistory = onOpenHistory
        self.onOpenWelcome = onOpenWelcome
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        // 不用系统 crossfade：它按旧尺寸截取旧页面快照，窗口尺寸变化时快照错位、与新页面叠在一起
        transitionOptions = [.allowUserInteraction]
        canPropagateSelectedChildViewControllerTitle = false
        for tab in SettingsTab.allCases {
            let root = tab.makeView(onOpenHistory: onOpenHistory, onOpenWelcome: onOpenWelcome)
                .frame(width: tab.size.width, height: tab.size.height)
            let host = NSHostingController(rootView: root)
            host.preferredContentSize = tab.size
            let item = NSTabViewItem(viewController: host)
            item.label = tab.title
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
            item.identifier = tab.rawValue
            addTabViewItem(item)
        }
    }

    public func select(_ tab: SettingsTab) {
        if let idx = SettingsTab.allCases.firstIndex(of: tab) { selectedTabViewItemIndex = idx }
    }

    public override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let item = tabViewItem, let window = view.window,
              let tab = SettingsTab(rawValue: item.identifier as? String ?? "") else { return }
        window.title = tab.title
        // 窗口尺寸由 NSTabViewController 按 preferredContentSize 自动调整；
        // 再叠加自定义的窗口帧动画会与之冲突，过渡中出现错位的工具栏背景和分隔线
        guard window.isVisible, let content = item.view else { return }
        content.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            content.animator().alphaValue = 1
        }
    }
}
