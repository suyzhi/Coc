import SwiftUI
import CocCore
import CocSystem

/// 原文输入带：自增高多行输入框、悬停快捷操作、圆形翻译按钮与提示条。
struct TranslateSourceStrip: View {
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var speaker = Speaker.shared
    let fontSize: CGFloat

    @State private var inputHeight: CGFloat = 24
    @State private var sourceHover = false

    var body: some View {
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
}
