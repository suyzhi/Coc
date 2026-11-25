import SwiftUI
import CocSystem

/// 按压轻弹性缩放按钮样式。
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// 小图标按钮（悬停高亮 + 按压缩放）。
struct IconButton: View {
    let symbol: String
    var help: String = ""
    var active = false
    var size: CGFloat = 12
    var tint: Color = .accentColor
    var rotation: Double = 0
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(active ? tint : (hover ? Color.primary : Color.secondary))
                .contentTransition(.symbolEffect(.replace))
                .rotationEffect(.degrees(rotation))
                .frame(width: size + 13, height: size + 11)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(hover ? 0.09 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(help)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
    }
}

/// 点击后图标短暂变为对勾的复制按钮。
struct CopyButton: View {
    let text: () -> String
    var help = "复制"
    @State private var copied = false

    var body: some View {
        IconButton(symbol: copied ? "checkmark" : "doc.on.doc", help: help, active: copied, tint: .green) {
            Clipboard.copy(text())
            withAnimation(.snappy) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation(.snappy) { copied = false } }
        }
    }
}

/// 加载骨架（流光动画）。
struct ShimmerLines: View {
    var lines = 2
    @State private var phase: CGFloat = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(0..<lines, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 9)
                    .frame(maxWidth: i == lines - 1 ? 160 : .infinity, alignment: .leading)
            }
        }
        .overlay(
            GeometryReader { g in
                LinearGradient(colors: [.clear, Color.white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.5)
                    .offset(x: phase * g.size.width)
            }
            .mask(VStack(alignment: .leading, spacing: 7) {
                ForEach(0..<lines, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4).frame(height: 9)
                        .frame(maxWidth: i == lines - 1 ? 160 : .infinity, alignment: .leading)
                }
            })
        )
        .padding(.vertical, 3)
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { phase = 1.5 }
        }
    }
}
