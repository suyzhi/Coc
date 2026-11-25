import SwiftUI

// MARK: - 偏好设置统一设计组件（现代 macOS 26 侧栏卡片风格，与主翻译液态玻璃视觉一脉相承）

/// 设置页顶部大标题与简介。
struct SettingsPageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, subtitle: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.bottom, 4)
    }
}

extension SettingsPageHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String) {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }
}

/// 分组卡片容器：带柔和玻璃高光边框与圆角层级。
struct SettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        let isDark = colorScheme == .dark
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)
            }

            VStack(spacing: 0) {
                content()
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.055) : Color.white.opacity(0.78))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.16 : 0.90),
                                Color.primary.opacity(isDark ? 0.08 : 0.09),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: Color.black.opacity(isDark ? 0.18 : 0.04), radius: 8, y: 2)

            if let footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 卡片内标准单行设置项（支持图标、副标题说明与右侧控件）。
struct SettingsRow<Control: View>: View {
    var icon: String? = nil
    var iconTint: Color = .accentColor
    let title: String
    var detail: String? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(iconTint.gradient)
                    )
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10.5)
    }
}

/// 卡片内柔和细分割线。
struct SettingsRowDivider: View {
    var inset: CGFloat = 14

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.75)
            .padding(.horizontal, inset)
    }
}

/// 数值读数小胶囊（用于 Slider 旁显示 `520 px`、`0.30` 等）。
struct SettingsValueBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(Color.primary.opacity(0.07))
            )
    }
}

/// 偏好设置页内带轻高光的胶囊按钮。
struct SettingsPillButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    var symbol: String? = nil
    var tint: Color? = nil
    var destructive = false
    var prominent = false
    var disabled = false
    let action: () -> Void

    @State private var hover = false

    private var accentColor: Color {
        if destructive { return .red }
        return tint ?? .accentColor
    }

    var body: some View {
        let isDark = colorScheme == .dark
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 5.5)
            .background {
                if prominent {
                    Capsule().fill(accentColor.opacity(hover ? 0.92 : 0.82))
                } else {
                    Capsule().fill(
                        destructive
                            ? Color.red.opacity(hover ? 0.18 : 0.11)
                            : (isDark ? Color.white.opacity(hover ? 0.14 : 0.08) : Color.black.opacity(hover ? 0.09 : 0.05))
                    )
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    prominent
                        ? Color.white.opacity(0.28)
                        : (destructive ? Color.red.opacity(0.24) : Color.primary.opacity(0.10)),
                    lineWidth: 0.7
                )
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .onHover { h in withAnimation(.easeOut(duration: 0.14)) { hover = h } }
    }

    private var foregroundColor: Color {
        if prominent { return .white }
        if destructive { return .red }
        return .primary
    }
}
