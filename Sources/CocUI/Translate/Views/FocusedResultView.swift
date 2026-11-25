import SwiftUI

/// 聚焦结果画布（单引擎大字阅读）。
struct FocusedResultView: View {
    @ObservedObject var result: ServiceResult
    @ObservedObject var vm: TranslationViewModel
    let fontSize: CGFloat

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
                TranslationErrorBanner(error: err) { vm.run(result) }
            } else {
                if !result.reasoning.isEmpty {
                    ReasoningDisclosureView(
                        reasoning: result.reasoning,
                        isThinking: result.text.isEmpty && result.loading
                    )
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
}
