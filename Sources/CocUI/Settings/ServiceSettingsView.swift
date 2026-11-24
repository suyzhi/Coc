import SwiftUI
import CocCore

struct ServiceSettings: View {
    @ObservedObject var s = AppSettings.shared
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 230)
            Divider()
            Group {
                if let id = selection, let idx = s.data.services.firstIndex(where: { $0.id == id }) {
                    ServiceEditor(config: $s.data.services[idx])
                        .id(id)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(.tertiary)
                        Text("选择左侧的服务进行编辑").foregroundStyle(.secondary)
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

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach($s.data.services) { $svc in
                    HStack(spacing: 9) {
                        ServiceBadge(type: svc.type, size: 24)
                            .opacity(svc.enabled ? 1 : 0.4)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(svc.name).lineLimit(1)
                            Text(subtitle(svc)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Toggle("", isOn: $svc.enabled.animation(.snappy))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }
                    .tag(svc.id)
                    .padding(.vertical, 3)
                    .contextMenu {
                        Button("复制一份") { duplicate(svc.id) }
                        Button("删除", role: .destructive) { remove(svc.id) }
                    }
                }
                .onMove { s.data.services.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.sidebar)
            .animation(.snappy, value: s.data.services.map(\.id))

            Divider()
            HStack(spacing: 6) {
                Menu {
                    Section("AI 服务") {
                        ForEach(ProviderPreset.ai) { p in Button(p.name) { add(p) } }
                    }
                    Section("翻译服务") {
                        ForEach([ServiceType.google, .apple, .deepl]) { t in Button(t.title) { add(t) } }
                    }
                } label: {
                    Label("添加", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                Text("拖动排序").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
    }

    private func subtitle(_ svc: ServiceConfig) -> String {
        guard svc.type.isAI else { return svc.type.title }
        let purpose = PromptPreset.match(svc)?.title ?? "自定义提示词"
        return svc.manualTrigger ? "\(purpose) · 点击时请求" : purpose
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
