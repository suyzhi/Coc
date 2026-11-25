import SwiftUI
import AppKit
import Combine
import CocCore
import CocSystem

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general, services, shortcuts, advanced
    public var id: String { rawValue }

    public static let windowSize = CGSize(width: 860, height: 620)

    public var title: String {
        switch self {
        case .general: return "通用"
        case .services: return "翻译服务"
        case .shortcuts: return "快捷键"
        case .advanced: return "高级"
        }
    }

    public var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .services: return "sparkles"
        case .shortcuts: return "command"
        case .advanced: return "slider.horizontal.3"
        }
    }

    public var tint: Color {
        switch self {
        case .general: return Color(red: 0.25, green: 0.55, blue: 0.98)
        case .services: return Color(red: 0.54, green: 0.36, blue: 0.96)
        case .shortcuts: return Color(red: 0.95, green: 0.52, blue: 0.20)
        case .advanced: return Color(red: 0.22, green: 0.72, blue: 0.56)
        }
    }

    public var size: CGSize { Self.windowSize }
}

@MainActor
private final class SettingsNavModel: ObservableObject {
    @Published var selected: SettingsTab = .general
}

/// 现代 macOS 26 侧边栏偏好设置控制器（统一尺寸，无切页跳变）。
@MainActor
public final class SettingsTabController: NSViewController {
    private let nav = SettingsNavModel()
    private let onOpenHistory: () -> Void
    private let onOpenWelcome: () -> Void
    private var hosting: NSHostingController<SettingsRootView>?

    public init(onOpenHistory: @escaping () -> Void = {}, onOpenWelcome: @escaping () -> Void = {}) {
        self.onOpenHistory = onOpenHistory
        self.onOpenWelcome = onOpenWelcome
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func loadView() {
        let root = SettingsRootView(
            nav: nav,
            onOpenHistory: onOpenHistory,
            onOpenWelcome: onOpenWelcome
        )
        let host = NSHostingController(rootView: root)
        host.view.frame = NSRect(origin: .zero, size: SettingsTab.windowSize)
        addChild(host)
        view = host.view
        hosting = host
    }

    public func select(_ tab: SettingsTab) {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
            nav.selected = tab
        }
    }
}

// MARK: - 偏好设置主界面（半透明毛玻璃侧栏 + 卡片式内容区）

private struct SettingsRootView: View {
    @ObservedObject var nav: SettingsNavModel
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var history = HistoryStore.shared
    @Environment(\.colorScheme) private var colorScheme

    let onOpenHistory: () -> Void
    let onOpenWelcome: () -> Void

    @Namespace private var activeNS
    @Namespace private var hoverNS
    @State private var hoveredTab: SettingsTab?
    @State private var historyHover = false
    @State private var missingPermission = !Permissions.accessibilityGranted || !Permissions.screenRecordingGranted

    private let permTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 204)

            Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09))
                .frame(width: 0.75)
                .ignoresSafeArea()

            detailCanvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 760, minHeight: 540)
        .ignoresSafeArea()
        .onReceive(permTimer) { _ in
            missingPermission = !Permissions.accessibilityGranted || !Permissions.screenRecordingGranted
        }
    }

    // MARK: - 左侧毛玻璃导航栏

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 顶部留白避开红绿灯按钮，并支持拖动窗口
            WindowDragArea()
                .frame(height: 36)

            // 品牌头
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 30, height: 30)
                    .shadow(color: Color.accentColor.opacity(0.28), radius: 6, y: 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Coc 翻译")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("v\(appVersion)")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
            .background(WindowDragArea())

            // 导航项列表
            VStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { tab in
                    sidebarItem(tab)
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 16)

            // 底部快捷入口：历史记录与收藏
            OpticalHairline()
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

            Button(action: onOpenHistory) {
                HStack(spacing: 9) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(historyHover ? .primary : .secondary)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                    Text("历史与收藏")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(historyHover ? .primary : Color.primary.opacity(0.84))
                    Spacer(minLength: 0)
                    if !history.items.isEmpty {
                        Text("\(history.items.count)")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(historyHover ? 0.08 : 0))
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .onHover { h in withAnimation(.easeOut(duration: 0.14)) { historyHover = h } }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
        .background(VisualEffectBackground(material: .sidebar))
    }

    private func sidebarItem(_ tab: SettingsTab) -> some View {
        let selected = nav.selected == tab
        let hovered = hoveredTab == tab
        let isDark = colorScheme == .dark

        return Button {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                nav.selected = tab
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(selected ? .white : tab.tint)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selected ? AnyShapeStyle(tab.tint.gradient) : AnyShapeStyle(tab.tint.opacity(isDark ? 0.18 : 0.13)))
                    )

                Text(tab.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .primary : Color.primary.opacity(hovered ? 0.95 : 0.80))

                Spacer(minLength: 0)

                if tab == .general && missingPermission {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 7, height: 7)
                } else if tab == .services {
                    let count = settings.enabledServices.count
                    Text("\(count)")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(selected ? .primary : .secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(selected ? 0.11 : 0.07)))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background {
                ZStack {
                    if hovered && !selected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                            .matchedGeometryEffect(id: "settingsHover", in: hoverNS)
                            .transition(.opacity)
                    }
                    if selected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isDark ? Color.white.opacity(0.11) : Color.white.opacity(0.85))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(isDark ? 0.24 : 0.95), Color.primary.opacity(0.07)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.75
                                    )
                            )
                            .shadow(color: Color.black.opacity(isDark ? 0.22 : 0.06), radius: 5, y: 1.5)
                            .matchedGeometryEffect(id: "settingsActive", in: activeNS)
                    }
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { entering in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                if entering {
                    hoveredTab = tab
                } else if hoveredTab == tab {
                    hoveredTab = nil
                }
            }
        }
    }

    // MARK: - 右侧主内容画布

    private var detailCanvas: some View {
        ZStack {
            VisualEffectBackground(material: .underWindowBackground)
                .ignoresSafeArea()

            Group {
                switch nav.selected {
                case .general:
                    GeneralSettings()
                case .services:
                    ServiceSettings()
                case .shortcuts:
                    ShortcutSettings()
                case .advanced:
                    AdvancedSettings(onOpenHistory: onOpenHistory, onOpenWelcome: onOpenWelcome)
                }
            }
            .id(nav.selected)
            .transition(.opacity)
        }
        .animation(.easeOut(duration: 0.16), value: nav.selected)
    }
}
