import SwiftUI
import CocCore

/// 翻译面板顶栏：模式标识、语言切换胶囊与滑移液滴控制按钮组。
struct TranslateHeaderBar: View {
    private enum ToolbarControl: Hashable { case pin, favorite, more, close }

    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var settings: AppSettings
    let onClose: () -> Void
    let onOpenSettings: () -> Void
    let onOpenHistory: () -> Void

    @Namespace private var toolbarHoverNS
    @State private var hoveredControl: ToolbarControl?
    @State private var swapTurns = 0.0

    private var splitMode: Bool { settings.data.splitCompareMode }

    var body: some View {
        HStack(spacing: 8) {
            modeChip
            languageCapsule

            Spacer(minLength: 8)

            controlGroup
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(WindowDragArea())
    }

    private var modeChip: some View {
        HStack(spacing: 5) {
            Image(systemName: vm.mode.symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.75))
                .contentTransition(.symbolEffect(.replace))
            Text(vm.mode.shortTitle)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.primary)
                .contentTransition(.opacity)
            if vm.busy {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.75)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.snappy, value: vm.mode)
    }

    private var languageCapsule: some View {
        HStack(spacing: 1) {
            languageMenu(
                selection: $vm.sourceLang,
                autoDisplayTitle: vm.detected.map { "自动 (\($0.displayName))" } ?? "自动检测",
                autoMenuTitle: vm.detected.map { "自动检测（\($0.displayName)）" } ?? "自动检测"
            )
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { swapTurns += 180 }
                vm.swapLanguages()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.72))
                    .rotationEffect(.degrees(swapTurns))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .help("交换语言")
            languageMenu(
                selection: $vm.targetLang,
                autoDisplayTitle: vm.currentTarget.displayName,
                autoMenuTitle: "自动（\(vm.currentTarget.displayName)）",
                autoIcon: true
            )
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .liquidGlassCapsule()
    }

    private var controlGroup: some View {
        HStack(spacing: 2) {
            toolbarControlButton(
                id: .pin,
                symbol: vm.pinned ? "pin.fill" : "pin",
                help: "钉住窗口（⌘P）：失去焦点时不自动关闭",
                active: vm.pinned,
                tint: .accentColor,
                rotation: vm.pinned ? 0 : 45
            ) {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { vm.pinned.toggle() }
            }

            toolbarControlButton(
                id: .favorite,
                symbol: vm.favorite ? "star.fill" : "star",
                help: "收藏（⌘S）",
                active: vm.favorite,
                tint: .yellow
            ) {
                vm.toggleFavorite()
            }
            .symbolEffect(.bounce, value: vm.favorite)

            Menu {
                Button("历史记录与收藏", systemImage: "clock.arrow.circlepath") { onOpenHistory() }
                Button("偏好设置…", systemImage: "gearshape") { onOpenSettings() }
                Divider()
                Button(
                    splitMode ? "切换为标签聚焦（⌘\\）" : "切换为分栏对比（⌘\\）",
                    systemImage: splitMode ? "rectangle" : "rectangle.split.2x1"
                ) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        settings.data.splitCompareMode.toggle()
                    }
                }
            } label: {
                let hovered = hoveredControl == .more
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(hovered ? Color.primary : Color.primary.opacity(0.74))
                    .scaleEffect(hovered ? 1.08 : 1.0)
                    .frame(width: 28, height: 26)
                    .background {
                        if hovered {
                            SlidingLiquidDroplet()
                                .matchedGeometryEffect(id: "toolbarHoverDroplet", in: toolbarHoverNS)
                                .transition(.scale(scale: 0.72).combined(with: .opacity))
                        }
                    }
                    .contentShape(Capsule())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { entering in updateToolbarHover(.more, entering: entering) }
            .help("更多")

            toolbarControlButton(
                id: .close,
                symbol: "xmark",
                help: "关闭（Esc）",
                size: 11
            ) {
                onClose()
            }
        }
        .padding(2.5)
        .background(Capsule().fill(Color.primary.opacity(0.05)))
    }

    private func toolbarControlButton(
        id: ToolbarControl,
        symbol: String,
        help: String,
        active: Bool = false,
        size: CGFloat = 11.5,
        tint: Color = .accentColor,
        rotation: Double = 0,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredControl == id
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? tint : (hovered ? Color.primary : Color.primary.opacity(0.74)))
                .contentTransition(.symbolEffect(.replace))
                .rotationEffect(.degrees(rotation))
                .scaleEffect(hovered ? 1.08 : 1.0)
                .frame(width: 28, height: 26)
                .background {
                    ZStack {
                        if active {
                            Capsule()
                                .fill(tint.opacity(0.20))
                        }
                        if hovered {
                            SlidingLiquidDroplet(tint: active ? tint : nil)
                                .matchedGeometryEffect(id: "toolbarHoverDroplet", in: toolbarHoverNS)
                                .transition(.scale(scale: 0.72).combined(with: .opacity))
                        }
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { entering in updateToolbarHover(id, entering: entering) }
        .help(help)
    }

    private func updateToolbarHover(_ id: ToolbarControl, entering: Bool) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) {
            if entering {
                hoveredControl = id
            } else if hoveredControl == id {
                hoveredControl = nil
            }
        }
    }

    private func languageMenu(
        selection: Binding<Language>,
        autoDisplayTitle: String,
        autoMenuTitle: String,
        autoIcon: Bool = false
    ) -> some View {
        Menu {
            Button(autoMenuTitle) { choose(selection, .auto) }
            Divider()
            ForEach(Language.concrete) { lang in
                Button(lang.displayName) { choose(selection, lang) }
            }
        } label: {
            HStack(spacing: 3) {
                if selection.wrappedValue == .auto && autoIcon {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.primary.opacity(0.74))
                }
                Text(selection.wrappedValue == .auto ? autoDisplayTitle : selection.wrappedValue.displayName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func choose(_ selection: Binding<Language>, _ lang: Language) {
        guard selection.wrappedValue != lang else { return }
        selection.wrappedValue = lang
        if !vm.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { vm.translate() }
    }
}
