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

// MARK: - 统一单页液态玻璃架构（macOS 26 原生 .glassEffect，单层零嵌套）

/// 统一液态玻璃「书页」主面板（单层原生光学折射 + 自适应微着色保证深浅模式文字极清）。
private struct NativeLiquidGlassBookCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let cardTint = isDark ? Color(white: 0.09).opacity(0.42) : Color(white: 0.99).opacity(0.46)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular.tint(cardTint), in: shape)
        } else {
            content
                .background(
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(cardTint.opacity(0.6)))
                )
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.28 : 0.8), Color.primary.opacity(0.10)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: .black.opacity(isDark ? 0.42 : 0.16), radius: 18, y: 8)
        }
    }
}

/// 面板内柔和玻璃胶囊（语言切换条、分栏开关等）。
private struct SpecularGlassCapsuleModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var tint: Color?
    var prominent: Bool

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let baseFillOpacity: Double = prominent
            ? (isDark ? 0.16 : 0.68)
            : (isDark ? 0.08 : 0.42)
        let topRimOpacity: Double = isDark ? 0.28 : 0.78
        let bottomRimOpacity: Double = isDark ? 0.06 : 0.14

        content
            .background {
                Capsule()
                    .fill(Color.white.opacity(baseFillOpacity))
                    .overlay {
                        if let tint {
                            Capsule().fill(tint)
                        }
                    }
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(topRimOpacity),
                                Color.primary.opacity(bottomRimOpacity),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            }
    }
}

/// 在按钮组 / 标签栏内部自由滑移的液态高光水滴背景。
struct SlidingLiquidDroplet: View {
    @Environment(\.colorScheme) private var colorScheme
    var tint: Color? = nil

    var body: some View {
        let isDark = colorScheme == .dark
        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isDark ? 0.22 : 0.80),
                        Color.white.opacity(isDark ? 0.10 : 0.48),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                if let tint {
                    Capsule().fill(tint.opacity(isDark ? 0.24 : 0.18))
                }
            }
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.44 : 0.92),
                                Color.white.opacity(isDark ? 0.06 : 0.22),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.white.opacity(isDark ? 0.08 : 0.35), radius: 3, y: 0.5)
    }
}

extension View {
    /// 统一单页原生 macOS 26 液态玻璃主面板。
    func nativeGlassBookCard(cornerRadius: CGFloat = 22) -> some View {
        modifier(NativeLiquidGlassBookCardModifier(cornerRadius: cornerRadius))
    }

    /// 内部高光玻璃胶囊。
    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = true, prominent: Bool = false) -> some View {
        modifier(SpecularGlassCapsuleModifier(tint: tint, prominent: prominent))
    }

    /// 独立高度监听，不会与其他同级视图的 PreferenceKey 互相覆盖。
    func onHeightChange(_ onChange: @escaping (CGFloat) -> Void) -> some View {
        background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { onChange(geo.size.height) }
                    .onChange(of: geo.size.height) { _, h in onChange(h) }
            }
        )
    }
}

/// 光学细分割线：边缘轻度渐隐，在液态玻璃表面保持通透与秩序感。
struct OpticalHairline: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let midOpacity: Double = colorScheme == .dark ? 0.16 : 0.11
        LinearGradient(
            colors: [
                Color.primary.opacity(0.02),
                Color.primary.opacity(midOpacity),
                Color.primary.opacity(midOpacity),
                Color.primary.opacity(0.02),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 0.75)
    }
}

/// 玻璃蚀刻感快捷键徽标（例如 `⌘1`、`⌘R`）。
struct GlassKeycap: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String

    var body: some View {
        let isDark = colorScheme == .dark
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Color.primary.opacity(0.75))
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.10), lineWidth: 0.5)
            )
    }
}

// MARK: - 服务图标徽章

struct ServiceBadge: View {
    let type: ServiceType
    var size: CGFloat = 18

    static func colors(for type: ServiceType) -> [Color] {
        switch type {
        case .google: return [Color(red: 0.26, green: 0.52, blue: 0.96), Color(red: 0.2, green: 0.66, blue: 0.33)]
        case .apple: return [Color(white: 0.45), Color(white: 0.25)]
        case .deepl: return [Color(red: 0.06, green: 0.17, blue: 0.33), Color(red: 0.2, green: 0.4, blue: 0.7)]
        case .openai: return [Color(red: 0.45, green: 0.36, blue: 0.98), Color(red: 0.78, green: 0.35, blue: 0.9)]
        case .claude: return [Color(red: 0.85, green: 0.47, blue: 0.34), Color(red: 0.93, green: 0.62, blue: 0.4)]
        }
    }

    static func accent(for type: ServiceType) -> Color {
        colors(for: type).first ?? .accentColor
    }

    var body: some View {
        Image(systemName: type.symbol)
            .font(.system(size: size * 0.52, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(LinearGradient(colors: Self.colors(for: type), startPoint: .topLeading, endPoint: .bottomTrailing)))
    }
}

/// 精简服务色点（用于横向标签栏，降低视觉噪声）。
struct ServiceDot: View {
    let type: ServiceType
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(LinearGradient(colors: ServiceBadge.colors(for: type), startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .shadow(color: ServiceBadge.accent(for: type).opacity(0.45), radius: 2.5, y: 0.5)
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
