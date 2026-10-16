import SwiftUI
import AppKit
import Carbon.HIToolbox

/// 点击后录制一个全局快捷键。Esc 取消，⌫ 清除。
struct ShortcutRecorder: View {
    let action: HotkeyAction
    @ObservedObject var settings = AppSettings.shared
    @State private var recording = false
    @State private var monitor: Any?
    @State private var message: String?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(label)
                    .font(.system(size: 12, weight: recording ? .regular : .medium, design: .rounded))
                    .foregroundStyle(recording ? Color.accentColor : (combo == nil ? Color.secondary : Color.primary))
                    .frame(minWidth: 110)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(recording ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(recording ? Color.accentColor : Color.primary.opacity(0.12)))
            }
            .buttonStyle(.plain)

            // 始终占位：未设置或录制中时隐藏，避免录制按钮左右错位
            let canClear = combo != nil && !recording
            Button {
                settings.setCombo(nil, for: action)
                HotkeyManager.shared.reload()
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("清除快捷键")
            .opacity(canClear ? 1 : 0)
            .disabled(!canClear)
            .accessibilityHidden(!canClear)
            if let message {
                Text(message).font(.system(size: 11)).foregroundStyle(.orange)
            }
        }
        .onDisappear { if recording { stop() } }
    }

    private var combo: KeyCombo? { settings.combo(for: action) }

    private var label: String {
        if recording { return "请按下快捷键…" }
        return combo?.display ?? "点击录制"
    }

    private func start() {
        message = nil
        recording = true
        HotkeyManager.shared.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            handle(event)
            return nil
        }
    }

    private func stop() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        HotkeyManager.shared.resume()
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let code = Int(event.keyCode)
        if code == kVK_Escape && flags.isEmpty { stop(); return }
        if (code == kVK_Delete || code == kVK_ForwardDelete) && flags.isEmpty {
            settings.setCombo(nil, for: action)
            stop()
            return
        }
        let isFunctionKey = (KeyNames.special[code]?.hasPrefix("F") ?? false) && code != kVK_ForwardDelete
        guard !flags.isEmpty || isFunctionKey else {
            message = "需要包含 ⌘ ⌥ ⌃ ⇧ 中的至少一个"
            return
        }
        if flags == .shift && !isFunctionKey {
            message = "仅 ⇧ 组合会影响正常打字"
            return
        }
        let mods = KeyNames.carbonModifiers(from: flags)
        let display = KeyNames.modifierString(mods) + KeyNames.keyString(keyCode: code, event: event)
        let newCombo = KeyCombo(keyCode: UInt32(code), modifiers: mods, display: display)
        // 与其他动作冲突时，移除旧的绑定
        for other in HotkeyAction.allCases where other != action {
            if let c = settings.combo(for: other), c.keyCode == newCombo.keyCode && c.modifiers == newCombo.modifiers {
                settings.setCombo(nil, for: other)
                message = "已从「\(other.title)」移除该快捷键"
            }
        }
        settings.setCombo(newCombo, for: action)
        stop()
        if HotkeyManager.shared.failures.contains(action) {
            message = "注册失败：可能已被系统或其他应用占用"
        }
    }
}
