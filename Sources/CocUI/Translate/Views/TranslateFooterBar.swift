import SwiftUI
import CocCore
import CocSystem

/// 面板内嵌底部操作栏（与页面一体 + 滑移液滴反馈）。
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
            speakButton

            Spacer(minLength: 0)

            // 右侧共享凹槽轨：复制 + 重试（滑移液滴）
            HStack(spacing: 2) {
                copyButton
                retryButton
            }
            .padding(2.5)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var speakButton: some View {
        let canSpeak = !speakText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button {
            guard canSpeak else { return }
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
        .disabled(!canSpeak)
        .opacity(canSpeak ? 1 : 0.45)
        .onHover { h in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.74)) { speakHover = h }
        }
        .help(active.text.isEmpty ? "朗读原文" : "朗读译文")
    }

    private var copyButton: some View {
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
        .onHover { entering in updateActionHover(.copy, entering: entering) }
        .help("复制结果（⌘\(activeIndex + 1) / ⌘⇧C）")
    }

    private var retryButton: some View {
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
        .onHover { entering in updateActionHover(.retry, entering: entering) }
        .help(splitMode ? "重试全部服务（⌘R）" : "重试当前服务 · ⌘R 重试全部")
    }

    private func updateActionHover(_ id: ActionID, entering: Bool) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) {
            if entering { hoveredAction = id }
            else if hoveredAction == id { hoveredAction = nil }
        }
    }
}
