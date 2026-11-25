import AppKit
import Carbon.HIToolbox
import CocCore

/// 基于 Carbon RegisterEventHotKey 的全局快捷键（无需辅助功能权限，且会拦截按键不传给前台应用）。
@MainActor
public final class HotkeyManager {
    public static let shared = HotkeyManager()

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var eventHandler: EventHandlerRef?
    private var nextID: UInt32 = 1
    public private(set) var failures: [HotkeyAction] = []
    public var onTrigger: ((HotkeyAction) -> Void)?

    private init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { HotkeyManager.shared.fire(id) }
            return noErr
        }, 1, &spec, nil, &eventHandler)
    }

    private func fire(_ id: UInt32) { handlers[id]?() }

    /// 根据显式提供的快捷键映射表重新注册全部快捷键。
    public func reload(bindings: [HotkeyAction: KeyCombo]) {
        unregisterAll()
        failures = []
        for action in HotkeyAction.allCases {
            guard let combo = bindings[action] else { continue }
            let id = nextID
            nextID += 1
            var ref: EventHotKeyRef?
            let hkID = EventHotKeyID(signature: OSType(0x436F_6343), id: id) // 'CocC'
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, hkID, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs[id] = ref
                handlers[id] = { [weak self] in self?.onTrigger?(action) }
            } else {
                failures.append(action)
            }
        }
    }

    /// 根据当前应用设置重新注册全部快捷键。
    public func reload() {
        reload(bindings: AppSettings.shared.hotkeyBindings)
    }

    public func unregisterAll() {
        for (_, ref) in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        handlers.removeAll()
    }

    /// 录制快捷键时暂停，避免已注册的组合被拦截。
    public func suspend() { unregisterAll() }
    public func resume() { reload() }
}
