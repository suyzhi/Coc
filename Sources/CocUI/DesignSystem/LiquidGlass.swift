import SwiftUI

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

extension View {
    /// 统一单页原生 macOS 26 液态玻璃主面板。
    func nativeGlassBookCard(cornerRadius: CGFloat = 22) -> some View {
        modifier(NativeLiquidGlassBookCardModifier(cornerRadius: cornerRadius))
    }

    /// 内部高光玻璃胶囊。
    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = true, prominent: Bool = false) -> some View {
        modifier(SpecularGlassCapsuleModifier(tint: tint, prominent: prominent))
    }
}
