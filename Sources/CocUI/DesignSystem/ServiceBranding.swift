import SwiftUI
import CocCore

/// 服务渐变图标徽章。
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

/// 精简服务色点（用于横向标签栏与分栏卡片，降低视觉噪声）。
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
