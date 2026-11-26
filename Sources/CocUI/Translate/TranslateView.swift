import SwiftUI
import CocCore

/// 翻译主面板的进场与退场动效参数（统一驱动视图动画与窗口退场时序）。
enum TranslatePanelMotion {
    /// 进场：保持原有 3D 书页抬起弹性曲线
    static let enterSpring: Animation = .spring(response: 0.36, dampingFraction: 0.80)

    /// 退场：模糊先行，居中缓缓缩小并柔和淡出
    static let exitScaleDuration: TimeInterval = 0.40
    static let exitBlurDuration: TimeInterval = 0.38
    static let exitOpacityDuration: TimeInterval = 0.38
    static let exitCleanupDelay: TimeInterval = 0.42

    static let exitScale: CGFloat = 0.82
    static let exitBlurRadius: CGFloat = 18

    static let exitScaleAnimation: Animation = .timingCurve(0.30, 0.04, 0.35, 1.0, duration: exitScaleDuration)
    static let exitBlurAnimation: Animation = .easeOut(duration: exitBlurDuration)
    static let exitOpacityAnimation: Animation = .timingCurve(0.40, 0.0, 0.45, 1.0, duration: exitOpacityDuration)
}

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
        // 进场：3D「从书桌拿起一本书」透视仰起 + 失焦淡入
        // 退场：居中缓缓缩小 + 光学模糊消散
        .scaleEffect(entryScale, anchor: .bottom)
        .offset(y: entryOffsetY)
        .rotation3DEffect(
            .degrees(entryTiltDegrees),
            axis: (x: 1, y: 0, z: 0),
            anchor: .bottom,
            anchorZ: 0,
            perspective: 0.45
        )
        .animation(entryTransformAnimation, value: phase)
        .scaleEffect(exitScale, anchor: .center)
        .animation(exitScaleAnimation, value: phase)
        .blur(radius: stageBlurRadius)
        .animation(blurAnimation, value: phase)
        .opacity(stageOpacity)
        .animation(opacityAnimation, value: phase)
        .allowsHitTesting(phase == .presented)
        .background(Color.clear)
        .ignoresSafeArea()
        .onChange(of: vm.results.count) { _, _ in syncWindowHeight() }
        .onChange(of: splitMode) { _, _ in syncWindowHeight() }
    }

    private var phase: PresentationPhase { vm.presentationPhase }

    // 进场专属几何（保持原 3D 书页抬起动效）
    private var entryScale: CGFloat { phase == .preparingEntry ? 0.86 : 1.0 }
    private var entryOffsetY: CGFloat { phase == .preparingEntry ? 26 : 0 }
    private var entryTiltDegrees: Double { phase == .preparingEntry ? 24 : 0 }

    // 退场专属几何（无倾角、无下落，居中缓缓向景深收缩）
    private var exitScale: CGFloat { phase == .dismissing ? TranslatePanelMotion.exitScale : 1.0 }

    private var stageBlurRadius: CGFloat {
        switch phase {
        case .preparingEntry: 10
        case .presented: 0
        case .dismissing: TranslatePanelMotion.exitBlurRadius
        }
    }

    private var stageOpacity: Double {
        phase == .presented ? 1 : 0
    }

    private var entryTransformAnimation: Animation? {
        switch phase {
        case .preparingEntry: nil
        case .presented: TranslatePanelMotion.enterSpring
        case .dismissing: TranslatePanelMotion.exitScaleAnimation
        }
    }

    private var exitScaleAnimation: Animation? {
        switch phase {
        case .preparingEntry: nil
        case .presented: TranslatePanelMotion.enterSpring
        case .dismissing: TranslatePanelMotion.exitScaleAnimation
        }
    }

    private var blurAnimation: Animation? {
        switch phase {
        case .preparingEntry: nil
        case .presented: TranslatePanelMotion.enterSpring
        case .dismissing: TranslatePanelMotion.exitBlurAnimation
        }
    }

    private var opacityAnimation: Animation? {
        switch phase {
        case .preparingEntry: nil
        case .presented: TranslatePanelMotion.enterSpring
        case .dismissing: TranslatePanelMotion.exitOpacityAnimation
        }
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
