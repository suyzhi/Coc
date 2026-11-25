import SwiftUI
import CocCore
import CocSystem

/// 分栏对比视图（双列光学卡片 + 按需服务芯片）。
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
            TranslationErrorBanner(error: err, compact: true) { vm.run(result) }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !result.reasoning.isEmpty {
                    ReasoningDisclosureView(
                        reasoning: result.reasoning,
                        isThinking: result.text.isEmpty,
                        compact: true
                    )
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
