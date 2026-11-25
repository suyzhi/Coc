import SwiftUI
import CocCore

struct ServiceSettings: View {
    @ObservedObject var s = AppSettings.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 0) {
            serviceListColumn
                .frame(width: 232)

            Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08))
                .frame(width: 0.75)

            Group {
                if let id = selection, let idx = s.data.services.firstIndex(where: { $0.id == id }) {
                    ServiceEditor(config: $s.data.services[idx])
                        .id(id)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.tertiary)
                        Text("选择左侧的服务进行配置")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.15), value: selection)
        }
        .onAppear {
            // 调试：COC_SERVICE_INDEX=n 直接选中第 n 个服务
            if let i = ProcessInfo.processInfo.environment["COC_SERVICE_INDEX"].flatMap(Int.init), s.data.services.indices.contains(i) {
                selection = s.data.services[i].id
            }
            if selection == nil { selection = s.data.services.first?.id }
        }
    }

    private var serviceListColumn: some View {
        let isDark = colorScheme == .dark
        return VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("翻译服务")
                        .font(.system(size: 15, weight: .bold))
                    Text("\(s.enabledServices.count) / \(s.data.services.count) 已启用")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Section("AI 服务") {
                        ForEach(ProviderPreset.ai) { p in Button(p.name) { add(p) } }
                    }
                    Section("传统 / 离线翻译") {
                        ForEach([ServiceType.google, .apple, .deepl]) { t in Button(t.title) { add(t) } }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("添加")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.accentColor.gradient))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("添加翻译或 AI 服务")
            }
            .padding(.horizontal, 14)
            .padding(.top, 24)
            .padding(.bottom, 12)

            OpticalHairline()
                .padding(.horizontal, 12)

            List {
                ForEach($s.data.services) { $svc in
                    let isSelected = selection == svc.id
                    HStack(spacing: 10) {
                        ServiceBadge(type: svc.type, size: 26)
                            .opacity(svc.enabled ? 1 : 0.42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(svc.name)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(svc.enabled ? .primary : .secondary)
                                .lineLimit(1)
                            Text(subtitle(svc))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Toggle("", isOn: $svc.enabled.animation(.snappy))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                isSelected
                                    ? (isDark ? Color.white.opacity(0.11) : Color.white.opacity(0.86))
                                    : Color.clear
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor.opacity(0.38) : Color.clear,
                                lineWidth: 0.8
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .onTapGesture { selection = svc.id }
                    .contextMenu {
                        Button("复制一份", systemImage: "plus.square.on.square") { duplicate(svc.id) }
                        Divider()
                        Button("删除", systemImage: "trash", role: .destructive) { remove(svc.id) }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 2.5, leading: 10, bottom: 2.5, trailing: 10))
                }
                .onMove { s.data.services.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .animation(.snappy, value: s.data.services.map(\.id))

            OpticalHairline()
                .padding(.horizontal, 12)

            HStack {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Text("拖动可排序 · 右键复制或删除")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(Color.primary.opacity(isDark ? 0.025 : 0.015))
    }

    private func subtitle(_ svc: ServiceConfig) -> String {
        guard svc.type.isAI else { return svc.type.title }
        let purpose = PromptPreset.match(svc)?.title ?? "自定义提示词"
        return svc.manualTrigger ? "\(purpose) · 按需" : purpose
    }

    private func add(_ provider: ProviderPreset) {
        var cfg = ServiceConfig.makeDefault(provider.type)
        cfg.name = provider.id == "custom" ? "AI 服务" : provider.name
        cfg.baseURL = provider.baseURL
        cfg.model = provider.model
        // 同一服务商已填过 Key 时直接复用
        if let existing = s.data.services.first(where: { $0.type == provider.type && $0.baseURL == provider.baseURL && !$0.apiKey.isEmpty }) {
            cfg.apiKey = existing.apiKey
        }
        append(cfg)
    }

    private func add(_ t: ServiceType) { append(.makeDefault(t)) }

    private func append(_ cfg: ServiceConfig) {
        withAnimation(.snappy) { s.data.services.append(cfg) }
        selection = cfg.id
    }

    private func remove(_ id: UUID) {
        guard let idx = s.data.services.firstIndex(where: { $0.id == id }) else { return }
        _ = withAnimation(.snappy) { s.data.services.remove(at: idx) }
        if selection == id {
            selection = s.data.services.indices.contains(idx) ? s.data.services[idx].id : s.data.services.last?.id
        }
    }

    private func duplicate(_ id: UUID) {
        guard let idx = s.data.services.firstIndex(where: { $0.id == id }) else { return }
        var copy = s.data.services[idx]
        copy.id = UUID()
        copy.name += " 副本"
        withAnimation(.snappy) { s.data.services.insert(copy, at: idx + 1) }
        selection = copy.id
    }
}
