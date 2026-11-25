import SwiftUI
import AppKit
import CocCore
import CocSystem

/// 点击后录制一个全局快捷键。Esc 取消，⌫ 清除。
struct ShortcutRecorder: View {
    let action: HotkeyAction
    @ObservedObject var settings = AppSettings.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var recording = false
    @State private var hover = false
    @State private var monitor: Any?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    recording ? stop() : start()
                } label: {
                    HStack(spacing: 5) {
                        if recording {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 6, height: 6)
                        }
                        Text(label)
                            .font(.system(size: 12, weight: recording ? .medium : .semibold, design: .rounded))
                            .foregroundStyle(recording ? Color.accentColor : (combo == nil ? Color.secondary : Color.primary))
                    }
                    .frame(minWidth: 112)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(pillBackground)
                    .overlay(pillBorder)
                    .shadow(color: recording ? Color.accentColor.opacity(0.28) : .clear, radius: 6, y: 1)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                .onHover { h in withAnimation(.easeOut(duration: 0.14)) { hover = h } }

                // 始终占位：未设置或录制中时隐藏，避免录制按钮左右错位
                let canClear = combo != nil && !recording
                Button {
                    settings.setCombo(nil, for: action)
                    HotkeyManager.shared.reload()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(PressableStyle())
                .help("清除快捷键")
                .opacity(canClear ? 0.85 : 0)
                .disabled(!canClear)
                .accessibilityHidden(!canClear)
            }

            if let message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: recording)
        .animation(.snappy, value: message)
        .onDisappear { if recording { stop() } }
    }

    private var pillBackground: some View {
        let isDark = colorScheme == .dark
        return Capsule().fill(
            recording
                ? Color.accentColor.opacity(isDark ? 0.22 : 0.14)
                : (isDark ? Color.white.opacity(hover ? 0.13 : 0.08) : Color.black.opacity(hover ? 0.08 : 0.05))
        )
    }

    private var pillBorder: some View {
        Capsule().strokeBorder(
            recording ? Color.accentColor.opacity(0.85) : Color.primary.opacity(hover ? 0.20 : 0.12),
            lineWidth: recording ? 1.1 : 0.75
        )
    }

    private var combo: KeyCombo? { settings.combo(for: action) }

    private var label: String {
        if recording { return "按下组合键…" }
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
        if code == KeyNames.escapeKeyCode && flags.isEmpty { stop(); return }
        if KeyNames.deleteKeyCodes.contains(code) && flags.isEmpty {
            settings.setCombo(nil, for: action)
            stop()
            return
        }
        let isFunctionKey = KeyNames.isFunctionKey(code)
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
