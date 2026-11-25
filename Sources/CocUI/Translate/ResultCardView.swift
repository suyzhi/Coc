import SwiftUI
import CocCore
import CocSystem

// MARK: - 横向服务标签（主书页卡内滑移水滴）

struct ServiceTabPill: View {
    @ObservedObject var result: ServiceResult
    let isSelected: Bool
    let isHovered: Bool
    let splitMode: Bool
    let activeNamespace: Namespace.ID
    let hoverNamespace: Namespace.ID
    let action: () -> Void
    let onHoverChange: (Bool) -> Void

    private var accent: Color { ServiceBadge.accent(for: result.config.type) }
    private var showActivePill: Bool { isSelected && !splitMode }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                statusIndicator
                Text(result.config.name)
                    .font(.system(size: 12, weight: showActivePill ? .semibold : .medium))
                    .foregroundStyle(labelStyle)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    if isHovered && !showActivePill {
                        Capsule()
                            .fill(Color.primary.opacity(0.09))
                            .matchedGeometryEffect(id: "tabHoverPill", in: hoverNamespace)
                            .transition(.opacity)
                    }
                    if showActivePill {
                        SlidingLiquidDroplet(tint: accent)
                            .matchedGeometryEffect(id: "activeServiceTab", in: activeNamespace)
                    }
                }
            }
            .scaleEffect(isHovered && !showActivePill ? 1.03 : 1.0)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover(perform: onHoverChange)
        .help(tabHelp)
    }

    private var labelStyle: Color {
        if showActivePill { return .primary }
        if result.config.manualTrigger && !result.started { return Color.primary.opacity(isHovered ? 0.85 : 0.56) }
        return isHovered ? .primary : Color.primary.opacity(0.76)
    }

    private var tabHelp: String {
        if result.config.manualTrigger && !result.started {
            return "\(result.config.name)（点击立即请求）"
        }
        return splitMode ? "聚焦查看「\(result.config.name)」" : result.config.name
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if result.loading {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.72)
                .frame(width: 10, height: 10)
        } else if result.error != nil {
            Circle()
                .fill(Color.red)
                .frame(width: 6.5, height: 6.5)
        } else if result.config.manualTrigger && !result.started {
            Image(systemName: "sparkles")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.55))
        } else {
            ServiceDot(type: result.config.type, size: 7)
        }
    }
}

// MARK: - 聚焦结果画布（单引擎大字阅读）

struct FocusedResultView: View {
    @ObservedObject var result: ServiceResult
    @ObservedObject var vm: TranslationViewModel
    let fontSize: CGFloat
    @State private var showReasoning = false

    private var isShortHero: Bool {
        let t = result.text
        return !t.isEmpty
            && t.count <= 48
            && !t.contains("\n")
            && !t.contains("#")
            && !t.contains("•")
            && !t.contains("- ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let err = result.error {
                errorBanner(err)
            } else {
                if !result.reasoning.isEmpty {
                    reasoningBlock
                }
                if result.text.isEmpty {
                    emptyOrLoadingState
                } else {
                    RichText(
                        text: result.text,
                        markdown: result.config.type.isAI,
                        fontSize: isShortHero ? max(fontSize + 5, 19) : fontSize + 0.5,
                        weight: isShortHero ? .medium : .regular,
                        lineSpacing: isShortHero ? 3 : 4.5,
                        streaming: result.loading
                    )
                    .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .animation(.easeOut(duration: 0.18), value: result.text.isEmpty)
        .animation(.easeOut(duration: 0.18), value: result.error)
    }

    private var reasoningBlock: some View {
        DisclosureGroup(isExpanded: $showReasoning) {
            Text(result.reasoning)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.primary.opacity(0.76))
                .lineSpacing(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        } label: {
            Label(result.text.isEmpty ? "正在思考…" : "思考过程", systemImage: "brain")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.75))
                .symbolEffect(.pulse, isActive: result.text.isEmpty && result.loading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
        )
    }

    @ViewBuilder
    private var emptyOrLoadingState: some View {
        if result.loading && result.reasoning.isEmpty {
            ShimmerLines(lines: 2)
                .padding(.vertical, 4)
                .transition(.opacity)
        } else if !result.started {
            if vm.lastRequest != nil {
                HStack(spacing: 10) {
                    Text("按需服务尚未请求")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.primary.opacity(0.72))
                    Button {
                        vm.run(result)
                    } label: {
                        Label("立即请求", systemImage: "sparkles")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(PressableStyle())
                    .liquidGlassCapsule(tint: ServiceBadge.accent(for: result.config.type).opacity(0.22), prominent: true)
                }
                .padding(.vertical, 6)
            } else {
                Text("输入或划词后，译文将在此处呈现")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.primary.opacity(0.58))
                    .padding(.vertical, 6)
            }
        }
    }

    private func errorBanner(_ err: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundStyle(.red)
                .padding(.top, 1)
            Text(err)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.primary.opacity(0.82))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                vm.run(result)
            } label: {
                Text("重试")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
            }
            .buttonStyle(PressableStyle())
            .liquidGlassCapsule(tint: Color.red.opacity(0.20), prominent: true)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.red.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.red.opacity(0.24), lineWidth: 0.75)
        )
    }
}

// MARK: - 分栏对比视图（双列光学卡片 + 按需服务芯片）

struct SplitCompareView: View {
    @ObservedObject var vm: TranslationViewModel
    let fontSize: CGFloat
    let availableWidth: CGFloat
    let onFocus: (ServiceResult) -> Void

    private var activePairs: [(Int, ServiceResult)] {
        vm.results.enumerated().filter { !$0.element.config.manualTrigger || $0.element.started }
    }

    private var unstartedManual: [ServiceResult] {
        vm.results.filter { $0.config.manualTrigger && !$0.started }
    }

    private var useTwoColumns: Bool {
        availableWidth >= 460 && activePairs.count >= 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if useTwoColumns {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(minimum: 180), spacing: 10, alignment: .top),
                        GridItem(.flexible(minimum: 180), spacing: 10, alignment: .top),
                    ],
                    alignment: .leading,
                    spacing: 10
                ) {
                    ForEach(activePairs, id: \.1.id) { index, item in
                        SplitCompareCard(result: item, vm: vm, index: index, fontSize: fontSize) {
                            onFocus(item)
                        }
                    }
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(activePairs, id: \.1.id) { index, item in
                        SplitCompareCard(result: item, vm: vm, index: index, fontSize: fontSize) {
                            onFocus(item)
                        }
                    }
                }
            }

            if !unstartedManual.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(unstartedManual) { r in
                            ManualTriggerChip(result: r) {
                                vm.run(r)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

struct SplitCompareCard: View {
    @ObservedObject var result: ServiceResult
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var speaker = Speaker.shared
    let index: Int
    let fontSize: CGFloat
    let onFocus: () -> Void

    @State private var showReasoning = false
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ServiceDot(type: result.config.type, size: 7.5)
                Text(result.config.name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.80))
                    .lineLimit(1)
                if result.loading {
                    ProgressView().controlSize(.mini).scaleEffect(0.72)
                }
                Spacer(minLength: 4)
                HStack(spacing: 1) {
                    if !result.text.isEmpty {
                        IconButton(
                            symbol: speaker.speakingID == result.id.uuidString ? "stop.fill" : "speaker.wave.2",
                            help: "朗读",
                            size: 10.5
                        ) {
                            Speaker.shared.toggle(result.text, language: vm.lastRequest?.to ?? .en, id: result.id.uuidString)
                        }
                        CopyButton(text: { result.text }, help: "复制（⌘\(index + 1)）")
                    }
                    if result.started && !result.loading {
                        IconButton(symbol: "arrow.clockwise", help: "重试", size: 10.5) { vm.run(result) }
                    }
                    IconButton(symbol: "arrow.up.left.and.arrow.down.right", help: "聚焦查看", size: 10) {
                        onFocus()
                    }
                }
                .opacity(hover ? 1 : 0)
            }
            .frame(height: 20)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { onFocus() }

            content
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.primary.opacity(hover ? 0.065 : 0.038))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(
                    result.error != nil
                        ? AnyShapeStyle(Color.red.opacity(0.32))
                        : AnyShapeStyle(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), Color.primary.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        ),
                    lineWidth: 0.75
                )
        )
        .onHover { h in withAnimation(.easeOut(duration: 0.14)) { hover = h } }
        .animation(.easeOut(duration: 0.18), value: result.error)
    }

    @ViewBuilder
    private var content: some View {
        if let err = result.error {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red.opacity(0.85))
                Text(err)
                    .foregroundStyle(Color.primary.opacity(0.80))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("重试") { vm.run(result) }.controlSize(.small)
            }
            .font(.system(size: 11.5))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !result.reasoning.isEmpty {
                    DisclosureGroup(isExpanded: $showReasoning) {
                        Text(result.reasoning)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.75))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } label: {
                        Label(result.text.isEmpty ? "思考中…" : "思考过程", systemImage: "brain")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.primary.opacity(0.65))
                    }
                }
                if result.text.isEmpty {
                    if result.loading && result.reasoning.isEmpty {
                        ShimmerLines(lines: 2)
                    } else if !result.started {
                        Text("回车开始翻译")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.55))
                    }
                } else {
                    RichText(
                        text: result.text,
                        markdown: result.config.type.isAI,
                        fontSize: fontSize,
                        streaming: result.loading
                    )
                }
            }
        }
    }
}

struct ManualTriggerChip: View {
    @ObservedObject var result: ServiceResult
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ServiceBadge.accent(for: result.config.type))
                Text(result.config.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hover ? .primary : Color.primary.opacity(0.78))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .liquidGlassCapsule(prominent: hover)
        }
        .buttonStyle(PressableStyle())
        .onHover { h in withAnimation(.easeOut(duration: 0.14)) { hover = h } }
        .help("点击请求「\(result.config.name)」")
    }
}

// MARK: - 面板内嵌底部操作栏（与页面一体 + 滑移液滴反馈）

struct TranslateFooterBar: View {
    @ObservedObject var active: ServiceResult
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var speaker = Speaker.shared
    let activeIndex: Int
    let splitMode: Bool

    private enum ActionID: Hashable { case copy, retry }

    @State private var copied = false
    @State private var speakHover = false
    @State private var hoveredAction: ActionID?
    @Namespace private var actionHoverNS

    private var targetResultToCopy: ServiceResult? {
        if !splitMode { return active.text.isEmpty ? nil : active }
        if !active.text.isEmpty { return active }
        return vm.results.first { !$0.text.isEmpty }
    }

    private var speakText: String {
        if !active.text.isEmpty { return active.text }
        return vm.input
    }

    private var speakID: String {
        active.text.isEmpty ? "source" : active.id.uuidString
    }

    private var speakLang: Language {
        if !active.text.isEmpty { return vm.lastRequest?.to ?? .en }
        return vm.detected ?? LanguageDetector.detect(vm.input)
    }

    private var isSpeaking: Bool {
        speaker.speakingID == speakID
    }

    private var hasInput: Bool {
        !vm.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(spacing: 8) {
            // 左侧：朗读
            Button {
                guard !speakText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                Speaker.shared.toggle(speakText, language: speakLang, id: speakID)
            } label: {
                HStack(spacing: 5.5) {
                    Image(systemName: isSpeaking ? "stop.fill" : "speaker.wave.2")
                        .font(.system(size: 11.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                    Text(isSpeaking ? "停止" : "朗读")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(isSpeaking ? Color.accentColor : Color.primary.opacity(speakHover ? 1.0 : 0.85))
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background {
                    if speakHover || isSpeaking {
                        SlidingLiquidDroplet(tint: isSpeaking ? .accentColor : nil)
                            .transition(.scale(scale: 0.82).combined(with: .opacity))
                    } else {
                        Capsule().fill(Color.primary.opacity(0.05))
                    }
                }
                .scaleEffect(speakHover ? 1.03 : 1.0)
                .contentShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .disabled(speakText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(speakText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            .onHover { h in
                withAnimation(.spring(response: 0.26, dampingFraction: 0.74)) { speakHover = h }
            }
            .help(active.text.isEmpty ? "朗读原文" : "朗读译文")

            Spacer(minLength: 0)

            // 右侧共享凹槽轨：复制 + 重试（滑移液滴）
            HStack(spacing: 2) {
                Button {
                    guard let target = targetResultToCopy else { return }
                    Clipboard.copy(target.text)
                    withAnimation(.snappy) { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        withAnimation(.snappy) { copied = false }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(copied ? .green : .primary)
                            .contentTransition(.symbolEffect(.replace))
                        Text(copied ? "已复制" : "复制")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(copied ? .green : .primary)
                        if !copied && activeIndex < 9 {
                            GlassKeycap(text: "⌘\(activeIndex + 1)")
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background {
                        if hoveredAction == .copy && targetResultToCopy != nil {
                            SlidingLiquidDroplet(tint: copied ? .green : nil)
                                .matchedGeometryEffect(id: "footerActionDroplet", in: actionHoverNS)
                                .transition(.scale(scale: 0.78).combined(with: .opacity))
                        }
                    }
                    .scaleEffect(hoveredAction == .copy && targetResultToCopy != nil ? 1.03 : 1.0)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(targetResultToCopy == nil)
                .opacity(targetResultToCopy == nil ? 0.45 : 1)
                .onHover { entering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) {
                        if entering { hoveredAction = .copy }
                        else if hoveredAction == .copy { hoveredAction = nil }
                    }
                }
                .help("复制结果（⌘\(activeIndex + 1) / ⌘⇧C）")

                Button {
                    if splitMode {
                        vm.retryAll()
                    } else if vm.lastRequest != nil {
                        vm.run(active)
                    } else {
                        vm.translate()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text("重试")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                        GlassKeycap(text: "⌘R")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background {
                        if hoveredAction == .retry && hasInput {
                            SlidingLiquidDroplet()
                                .matchedGeometryEffect(id: "footerActionDroplet", in: actionHoverNS)
                                .transition(.scale(scale: 0.78).combined(with: .opacity))
                        }
                    }
                    .scaleEffect(hoveredAction == .retry && hasInput ? 1.03 : 1.0)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(!hasInput)
                .opacity(hasInput ? 1 : 0.45)
                .onHover { entering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) {
                        if entering { hoveredAction = .retry }
                        else if hoveredAction == .retry { hoveredAction = nil }
                    }
                }
                .help(splitMode ? "重试全部服务（⌘R）" : "重试当前服务 · ⌘R 重试全部")
            }
            .padding(2.5)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
