import SwiftUI
import CocCore
import CocSystem

public struct TranslateView: View {
    public static let stageHorizontalInset: CGFloat = 28
    public static let stageTopInset: CGFloat = 26
    public static let stageBottomInset: CGFloat = 42

    private enum ToolbarControl: Hashable { case pin, favorite, more, close }

    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var speaker = Speaker.shared

    @Namespace private var toolbarHoverNS
    @Namespace private var tabNamespace
    @Namespace private var tabHoverNS

    @State private var inputHeight: CGFloat = 24
    @State private var sourceHover = false
    @State private var hoveredControl: ToolbarControl?
    @State private var hoveredTabID: UUID?
    @State private var splitHover = false
    @State private var swapTurns = 0.0

    @State private var chromeHeight: CGFloat = 148
    @State private var resultHeight: CGFloat = 76
    @State private var footerHeight: CGFloat = 46

    var onClose: () -> Void
    var onOpenSettings: () -> Void
    var onOpenHistory: () -> Void

    public init(
        vm: TranslationViewModel,
        onClose: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenHistory: @escaping () -> Void
    ) {
        self.vm = vm
        self.onClose = onClose
        self.onOpenSettings = onOpenSettings
        self.onOpenHistory = onOpenHistory
    }

    private var fontSize: CGFloat { settings.data.fontSize }
    private var splitMode: Bool { settings.data.splitCompareMode }

    public var body: some View {
        // 统一单页原生液态玻璃主面板（顶栏 + 原文 + 标签 + 译文 + 底部操作一体成型）
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                headerBar
                OpticalHairline()
                sourceStrip
                if !vm.results.isEmpty {
                    OpticalHairline()
                    serviceTabBar
                }
                OpticalHairline()
            }
            .onHeightChange { h in
                chromeHeight = h
                syncWindowHeight()
            }

            GeometryReader { geo in
                ScrollView(.vertical) {
                    resultStage(width: geo.size.width)
                        .frame(width: geo.size.width, alignment: .leading)
                        .onHeightChange { h in
                            resultHeight = h
                            syncWindowHeight()
                        }
                }
                .scrollIndicators(.automatic)
            }

            if !vm.results.isEmpty, let active = vm.activeResult {
                VStack(spacing: 0) {
                    OpticalHairline()
                    TranslateFooterBar(
                        active: active,
                        vm: vm,
                        activeIndex: vm.activeResultIndex ?? 0,
                        splitMode: splitMode
                    )
                }
                .onHeightChange { h in
                    footerHeight = h
                    syncWindowHeight()
                }
            }
        }
        .nativeGlassBookCard(cornerRadius: 22)
        .padding(.horizontal, Self.stageHorizontalInset)
        .padding(.top, Self.stageTopInset)
        .padding(.bottom, Self.stageBottomInset)
        // 3D「从书桌拿起一本书」透视仰起 + 失焦淡入淡出
        .scaleEffect(vm.presented ? 1.0 : 0.86, anchor: .bottom)
        .offset(y: vm.presented ? 0 : 26)
        .rotation3DEffect(
            .degrees(vm.presented ? 0 : 24),
            axis: (x: 1, y: 0, z: 0),
            anchor: .bottom,
            anchorZ: 0,
            perspective: 0.45
        )
        .blur(radius: vm.presented ? 0 : 10)
        .opacity(vm.presented ? 1 : 0)
        .animation(
            vm.presented
                ? .spring(response: 0.36, dampingFraction: 0.80)
                : .easeIn(duration: 0.24),
            value: vm.presented
        )
        .allowsHitTesting(vm.presented)
        .background(Color.clear)
        .ignoresSafeArea()
        .onChange(of: vm.results.count) { _, _ in syncWindowHeight() }
        .onChange(of: splitMode) { _, _ in syncWindowHeight() }
    }

    private func syncWindowHeight() {
        let footer = vm.results.isEmpty ? 0 : footerHeight
        let total = Self.stageTopInset
            + chromeHeight
            + max(resultHeight, 68)
            + footer
            + Self.stageBottomInset
        if abs(vm.contentHeight - total) > 0.5 {
            vm.contentHeight = total
        }
    }

    // MARK: - 顶栏（模式标识 + 语言胶囊 + 滑移液滴按钮组）

    private var headerBar: some View {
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
            Text(shortModeTitle)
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

    private var shortModeTitle: String {
        switch vm.mode {
        case .selection: return "划词"
        case .input: return "Coc"
        case .screenshot: return "截图"
        case .clipboard: return "剪贴板"
        case .history: return "历史"
        }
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
                Button(splitMode ? "切换为标签聚焦（⌘\\）" : "切换为分栏对比（⌘\\）",
                       systemImage: splitMode ? "rectangle" : "rectangle.split.2x1") {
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

    // MARK: - 原文输入带

    private var sourceStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                GrowingTextView(
                    text: $vm.input,
                    height: $inputHeight,
                    fontSize: fontSize + 1,
                    placeholder: "输入文本，回车翻译 · ⇧回车换行",
                    focusToken: vm.focusToken,
                    selectAllOnFocus: vm.focusSelectAll,
                    maxHeight: 150
                ) {
                    vm.translate()
                }
                .frame(height: inputHeight)
                .animation(.easeOut(duration: 0.14), value: inputHeight)

                HStack(spacing: 4) {
                    if sourceHover && !vm.input.isEmpty {
                        HStack(spacing: 0) {
                            IconButton(
                                symbol: speaker.speakingID == "source" ? "stop.fill" : "speaker.wave.2",
                                help: "朗读原文",
                                size: 11
                            ) {
                                Speaker.shared.toggle(vm.input, language: vm.detected ?? LanguageDetector.detect(vm.input), id: "source")
                            }
                            CopyButton(text: { vm.input }, help: "复制原文")
                            IconButton(symbol: "xmark.circle", help: "清空（⌘K）", size: 11) {
                                withAnimation(.snappy) { vm.clearInput() }
                            }
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }

                    translateOrbButton
                }
            }

            if let hint = vm.hint {
                Label(hint, systemImage: "info.circle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { sourceHover = h } }
        .animation(.snappy, value: vm.hint)
    }

    private var translateOrbButton: some View {
        Button {
            vm.translate()
        } label: {
            Image(systemName: "arrow.forward")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(
                    Circle().fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.80)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                )
                .overlay(
                    Circle().strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.48), Color.white.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: Color.accentColor.opacity(0.38), radius: 5, y: 2)
        }
        .buttonStyle(PressableStyle())
        .help("翻译（回车）· 重试（⌘R）")
    }

    // MARK: - 服务横向标签栏 + 分栏开关

    private var serviceTabBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(vm.results) { item in
                        ServiceTabPill(
                            result: item,
                            isSelected: vm.activeResult?.id == item.id,
                            isHovered: hoveredTabID == item.id,
                            splitMode: splitMode,
                            activeNamespace: tabNamespace,
                            hoverNamespace: tabHoverNS
                        ) {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                if splitMode {
                                    if item.config.manualTrigger && !item.started {
                                        vm.run(item)
                                    } else {
                                        settings.data.splitCompareMode = false
                                        vm.selectService(item)
                                    }
                                } else {
                                    vm.selectService(item)
                                }
                            }
                        } onHoverChange: { entering in
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                                if entering {
                                    hoveredTabID = item.id
                                } else if hoveredTabID == item.id {
                                    hoveredTabID = nil
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            if vm.results.count > 1 {
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                        settings.data.splitCompareMode.toggle()
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: splitMode ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                            .font(.system(size: 10.5, weight: .semibold))
                            .contentTransition(.symbolEffect(.replace))
                        Text("分栏")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(splitMode ? Color.accentColor : Color.primary.opacity(splitHover ? 0.95 : 0.76))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .liquidGlassCapsule(tint: splitMode ? Color.accentColor.opacity(0.20) : nil, prominent: splitMode || splitHover)
                    .scaleEffect(splitHover ? 1.03 : 1.0)
                }
                .buttonStyle(PressableStyle())
                .onHover { h in withAnimation(.spring(response: 0.26, dampingFraction: 0.74)) { splitHover = h } }
                .help(splitMode ? "切换回单栏聚焦（⌘\\）" : "分栏对比全部服务（⌘\\）")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - 结果主画布

    @ViewBuilder
    private func resultStage(width: CGFloat) -> some View {
        if vm.results.isEmpty {
            emptyServices
        } else if splitMode {
            SplitCompareView(vm: vm, fontSize: fontSize, availableWidth: width) { item in
                withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                    settings.data.splitCompareMode = false
                    vm.selectService(item)
                }
            }
            .transition(.opacity)
        } else if let active = vm.activeResult {
            FocusedResultView(result: active, vm: vm, fontSize: fontSize)
                .id(active.id)
                .transition(.opacity)
        }
    }

    private var emptyServices: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.stack.3d.up.slash")
                .font(.title2)
                .foregroundStyle(Color.primary.opacity(0.45))
            Text("还没有启用翻译服务")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.70))
            Button {
                onOpenSettings()
            } label: {
                Text("去添加服务")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }
            .buttonStyle(PressableStyle())
            .liquidGlassCapsule(tint: Color.accentColor.opacity(0.24), prominent: true)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}
