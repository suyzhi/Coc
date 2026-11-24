import SwiftUI
import AppKit
import CocCore
import CocSystem

// MARK: - 窗口拖动区域

struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - 毛玻璃背景

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

// MARK: - 小图标按钮（悬停高亮 + 按压缩放）

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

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

// MARK: - 加载骨架（流光动画）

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

// MARK: - 服务图标徽章

struct ServiceBadge: View {
    let type: ServiceType
    var size: CGFloat = 18

    var colors: [Color] {
        switch type {
        case .google: return [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.2, green: 0.66, blue: 0.33)]
        case .apple: return [Color(white: 0.45), Color(white: 0.25)]
        case .deepl: return [Color(red: 0.06, green: 0.17, blue: 0.33), Color(red: 0.2, green: 0.4, blue: 0.7)]
        case .openai: return [Color(red: 0.45, green: 0.36, blue: 0.98), Color(red: 0.78, green: 0.35, blue: 0.9)]
        case .claude: return [Color(red: 0.85, green: 0.47, blue: 0.34), Color(red: 0.93, green: 0.62, blue: 0.4)]
        }
    }

    var body: some View {
        Image(systemName: type.symbol)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
    }
}

// MARK: - 高度测量

struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension View {
    func measureHeight(_ onChange: @escaping (CGFloat) -> Void) -> some View {
        background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
            .onPreferenceChange(HeightKey.self, perform: onChange)
    }
}
