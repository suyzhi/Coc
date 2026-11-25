import SwiftUI

/// 推理过程折叠区块（聚焦画布与分栏卡片复用）。
struct ReasoningDisclosureView: View {
    let reasoning: String
    let isThinking: Bool
    var compact = false

    @State private var expanded = false

    var body: some View {
        let content = DisclosureGroup(isExpanded: $expanded) {
            Text(reasoning)
                .font(.system(size: compact ? 11 : 11.5))
                .foregroundStyle(Color.primary.opacity(compact ? 0.75 : 0.76))
                .lineSpacing(compact ? 0 : 3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, compact ? 0 : 6)
        } label: {
            Label(
                isThinking ? (compact ? "思考中…" : "正在思考…") : "思考过程",
                systemImage: "brain"
            )
            .font(.system(size: compact ? 11 : 11.5, weight: compact ? .regular : .medium))
            .foregroundStyle(Color.primary.opacity(compact ? 0.65 : 0.75))
            .symbolEffect(.pulse, isActive: !compact && isThinking)
        }

        if compact {
            content
        } else {
            content
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
                )
        }
    }
}

/// 翻译错误横幅（聚焦画布与分栏卡片复用）。
struct TranslationErrorBanner: View {
    let error: String
    var compact = false
    let onRetry: () -> Void

    var body: some View {
        if compact {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red.opacity(0.85))
                Text(error)
                    .foregroundStyle(Color.primary.opacity(0.80))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("重试", action: onRetry).controlSize(.small)
            }
            .font(.system(size: 11.5))
        } else {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.red)
                    .padding(.top, 1)
                Text(error)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.primary.opacity(0.82))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(action: onRetry) {
                    Text("重试")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(PressableStyle())
                .liquidGlassCapsule(tint: Color.red.opacity(0.20), prominent: true)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.red.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.red.opacity(0.24), lineWidth: 0.75)
            )
        }
    }
}
