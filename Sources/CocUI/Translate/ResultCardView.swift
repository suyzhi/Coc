import SwiftUI
import CocCore
import CocSystem

struct ResultCard: View {
    @ObservedObject var result: ServiceResult
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var speaker = Speaker.shared
    let index: Int
    let fontSize: CGFloat
    @State private var showReasoning = false
    @State private var hover = false
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !result.collapsed {
                content
                    .padding(.top, 7)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)),
                                            removal: .opacity))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(hover ? 0.055 : 0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(result.error != nil ? Color.red.opacity(0.35) : Color.primary.opacity(0.07), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 6)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85).delay(Double(index) * 0.04)) { appeared = true }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: result.collapsed)
        .animation(.easeOut(duration: 0.2), value: result.error)
    }

    private var header: some View {
        HStack(spacing: 7) {
            ServiceBadge(type: result.config.type, size: 17)
            Text(result.config.name)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if result.loading {
                ProgressView().controlSize(.mini).transition(.opacity)
            } else if result.collapsed && !result.started && result.config.manualTrigger {
                Text("点击请求")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                if !result.text.isEmpty && !result.collapsed {
                    IconButton(symbol: speaker.speakingID == result.id.uuidString ? "stop.fill" : "speaker.wave.2", help: "朗读", size: 11) {
                        Speaker.shared.toggle(result.text, language: vm.lastRequest?.to ?? .en, id: result.id.uuidString)
                    }
                    CopyButton(text: { result.text }, help: "复制（⌘\(index + 1)）")
                }
                if result.started && !result.loading {
                    IconButton(symbol: "arrow.clockwise", help: "重新请求", size: 11) { vm.run(result) }
                }
            }
            .opacity(hover ? 1 : 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(result.collapsed ? 0 : 90))
                .frame(width: 18, height: 20)
        }
        .frame(height: 22)
        .contentShape(Rectangle())
        .onTapGesture { vm.toggleCollapse(result) }
    }

    @ViewBuilder
    private var content: some View {
        if let err = result.error {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red.opacity(0.8))
                Text(err)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("重试") { vm.run(result) }.controlSize(.small)
            }
            .font(.system(size: 12))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !result.reasoning.isEmpty {
                    DisclosureGroup(isExpanded: $showReasoning) {
                        Text(result.reasoning)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } label: {
                        Label(result.text.isEmpty ? "思考中…" : "思考过程", systemImage: "brain")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .symbolEffect(.pulse, isActive: result.text.isEmpty && result.loading)
                    }
                }
                if result.text.isEmpty {
                    if result.loading && result.reasoning.isEmpty {
                        ShimmerLines(lines: 2).transition(.opacity)
                    } else if !result.started {
                        Text("回车开始翻译").font(.system(size: 12)).foregroundStyle(.tertiary)
                    }
                } else {
                    RichText(text: result.text, markdown: result.config.type.isAI, fontSize: fontSize,
                             streaming: result.loading)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: result.text.isEmpty)
        }
    }
}
