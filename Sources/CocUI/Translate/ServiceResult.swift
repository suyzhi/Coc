import Foundation
import Combine
import CocCore

/// 单个翻译服务在翻译面板中的实时运行状态。
@MainActor
public final class ServiceResult: ObservableObject, Identifiable {
    public nonisolated let config: ServiceConfig
    public nonisolated var id: UUID { config.id }
    @Published public var text = ""
    @Published public var reasoning = ""
    @Published public var error: String?
    @Published public var loading = false
    @Published public var collapsed: Bool
    @Published public var started = false
    var task: Task<Void, Never>?

    public init(config: ServiceConfig) {
        self.config = config
        self.collapsed = config.manualTrigger
    }

    public func reset() {
        task?.cancel()
        task = nil
        text = ""
        reasoning = ""
        error = nil
        loading = false
        started = false
    }
}
