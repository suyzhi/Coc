import SwiftUI
import CocCore

public struct TranslateView: View {
    public static let stageHorizontalInset: CGFloat = StageInsets.translate.horizontal
    public static let stageTopInset: CGFloat = StageInsets.translate.top
    public static let stageBottomInset: CGFloat = StageInsets.translate.bottom

    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var settings = AppSettings.shared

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
                TranslateHeaderBar(
                    vm: vm,
                    settings: settings,
                    onClose: onClose,
                    onOpenSettings: onOpenSettings,
                    onOpenHistory: onOpenHistory
                )
                OpticalHairline()
                TranslateSourceStrip(vm: vm, fontSize: fontSize)
                if !vm.results.isEmpty {
                    OpticalHairline()
                    TranslateServiceTabBar(vm: vm, settings: settings)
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
