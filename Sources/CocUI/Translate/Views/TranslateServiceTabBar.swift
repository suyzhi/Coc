import SwiftUI
import CocCore

/// 服务横向标签栏 + 分栏对比模式开关。
struct TranslateServiceTabBar: View {
    @ObservedObject var vm: TranslationViewModel
    @ObservedObject var settings: AppSettings

    @Namespace private var tabNamespace
    @Namespace private var tabHoverNS
    @State private var hoveredTabID: UUID?
    @State private var splitHover = false

    private var splitMode: Bool { settings.data.splitCompareMode }

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(vm.results) { item in
                        ServiceTabPill(
                            result: item,
                            isSelected: vm.activeResult?.id == item.id,
                            isHovered: hoveredTabID == item.id,
                            splitMode: splitMode,
                            activeNamespace: tabNamespace,
                            hoverNamespace: tabHoverNS
                        ) {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                if splitMode {
                                    if item.config.manualTrigger && !item.started {
                                        vm.run(item)
                                    } else {
                                        settings.data.splitCompareMode = false
                                        vm.selectService(item)
                                    }
                                } else {
                                    vm.selectService(item)
                                }
                            }
                        } onHoverChange: { entering in
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                                if entering {
                                    hoveredTabID = item.id
                                } else if hoveredTabID == item.id {
                                    hoveredTabID = nil
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            if vm.results.count > 1 {
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                        settings.data.splitCompareMode.toggle()
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: splitMode ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                            .font(.system(size: 10.5, weight: .semibold))
                            .contentTransition(.symbolEffect(.replace))
                        Text("分栏")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(splitMode ? Color.accentColor : Color.primary.opacity(splitHover ? 0.95 : 0.76))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .liquidGlassCapsule(tint: splitMode ? Color.accentColor.opacity(0.20) : nil, prominent: splitMode || splitHover)
                    .scaleEffect(splitHover ? 1.03 : 1.0)
                }
                .buttonStyle(PressableStyle())
                .onHover { h in withAnimation(.spring(response: 0.26, dampingFraction: 0.74)) { splitHover = h } }
                .help(splitMode ? "切换回单栏聚焦（⌘\\）" : "分栏对比全部服务（⌘\\）")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

/// 单个服务标签胶囊（支持滑移水滴选中态与悬停态）。
struct ServiceTabPill: View {
    @ObservedObject var result: ServiceResult
    let isSelected: Bool
    let isHovered: Bool
    let splitMode: Bool
    let activeNamespace: Namespace.ID
    let hoverNamespace: Namespace.ID
    let action: () -> Void
    let onHoverChange: (Bool) -> Void

    private var accent: Color { ServiceBadge.accent(for: result.config.type) }
    private var showActivePill: Bool { isSelected && !splitMode }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                statusIndicator
                Text(result.config.name)
                    .font(.system(size: 12, weight: showActivePill ? .semibold : .medium))
                    .foregroundStyle(labelStyle)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    if isHovered && !showActivePill {
                        Capsule()
                            .fill(Color.primary.opacity(0.09))
                            .matchedGeometryEffect(id: "tabHoverPill", in: hoverNamespace)
                            .transition(.opacity)
                    }
                    if showActivePill {
                        SlidingLiquidDroplet(tint: accent)
                            .matchedGeometryEffect(id: "activeServiceTab", in: activeNamespace)
                    }
                }
            }
            .scaleEffect(isHovered && !showActivePill ? 1.03 : 1.0)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover(perform: onHoverChange)
        .help(tabHelp)
    }

    private var labelStyle: Color {
        if showActivePill { return .primary }
        if result.config.manualTrigger && !result.started { return Color.primary.opacity(isHovered ? 0.85 : 0.56) }
        return isHovered ? .primary : Color.primary.opacity(0.76)
    }

    private var tabHelp: String {
        if result.config.manualTrigger && !result.started {
            return "\(result.config.name)（点击立即请求）"
        }
        return splitMode ? "聚焦查看「\(result.config.name)」" : result.config.name
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if result.loading {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.72)
                .frame(width: 10, height: 10)
        } else if result.error != nil {
            Circle()
                .fill(Color.red)
                .frame(width: 6.5, height: 6.5)
        } else if result.config.manualTrigger && !result.started {
            Image(systemName: "sparkles")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.55))
        } else {
            ServiceDot(type: result.config.type, size: 7)
        }
    }
}
