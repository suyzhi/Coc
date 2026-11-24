import SwiftUI
import Combine
import CocCore
import CocSystem

/// 首次启动引导：授权 → 可选填写 AI Key → 开始使用。
public struct WelcomeView: View {
    @ObservedObject var settings = AppSettings.shared
    @State private var ax = Permissions.accessibilityGranted
    @State private var screen = Permissions.screenRecordingGranted
    @State private var deepseekKey = ""
    @State private var appeared = false
    @State private var logoBounce = 0
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var onDone: () -> Void

    public init(onDone: @escaping () -> Void) {
        self.onDone = onDone
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 76, height: 76)
                    .shadow(color: .purple.opacity(0.3), radius: 12, y: 6)
                    .rotationEffect(.degrees(logoBounce > 0 ? 0 : -8))
                    .scaleEffect(appeared ? 1 : 0.6)
                    .opacity(appeared ? 1 : 0)
                Text("欢迎使用 Coc 翻译")
                    .font(.system(size: 22, weight: .bold))
                Text("划词、截图、输入，随手翻译与解释")
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 28)
            .padding(.bottom, 20)

            VStack(spacing: 10) {
                step(1, "辅助功能权限", "用于获取选中的文本", done: ax) {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                }
                step(2, "屏幕录制权限", "用于截图翻译（可稍后开启）", done: screen) {
                    Permissions.requestScreenRecording()
                    Permissions.openScreenRecordingSettings()
                }
                aiStep
            }
            .padding(.horizontal, 24)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 12)
            if !ax || !screen {
                Text("已在系统设置中打开却仍未生效？点对应项的「重置」后重新打开；屏幕录制开启后点「重启」。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                    .padding(.top, 8)
            }

            HStack(spacing: 14) {
                shortcutChip("⌥D", "划词")
                shortcutChip("⌥A", "输入")
                shortcutChip("⌥S", "截图")
                shortcutChip("⌥V", "剪贴板")
            }
            .padding(.top, 18)
            .opacity(appeared ? 1 : 0)

            Spacer(minLength: 16)

            Button {
                finish()
            } label: {
                Text("开始使用")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .frame(width: 460, height: 600)
        .background(VisualEffectBackground(material: .underWindowBackground))
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.7)) { appeared = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { logoBounce += 1 }
        }
        .onReceive(timer) { _ in
            withAnimation(.snappy) {
                ax = Permissions.accessibilityGranted
                screen = Permissions.screenRecordingGranted
            }
        }
    }

    private func step(_ n: Int, _ title: String, _ detail: String, done: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(done ? Color.green : Color.accentColor.opacity(0.15))
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.accentColor)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !done {
                HStack(spacing: 4) {
                    Button("去开启", action: action)
                    Button("重置") { Permissions.resetAndRequest(accessibility: n == 1) }
                    if n == 2 { Button("重启") { Permissions.relaunch() } }
                }
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private var aiStep: some View {
        let hasKey = !deepseekKey.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(hasKey ? Color.green : Color.accentColor.opacity(0.15))
                    if hasKey {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    } else {
                        Text("3").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.accentColor)
                    }
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 翻译（可选）").font(.system(size: 13, weight: .semibold))
                    Text("填入 DeepSeek API Key 即可启用，其他服务商可在设置中添加").font(.caption).foregroundStyle(.secondary)
                }
            }
            SecureField("sk-…", text: $deepseekKey)
                .textFieldStyle(.roundedBorder)
                .padding(.leading, 38)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
        .animation(.snappy, value: hasKey)
    }

    private func shortcutChip(_ key: String, _ title: String) -> some View {
        VStack(spacing: 4) {
            Text(key)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)))
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func finish() {
        let key = deepseekKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            if let idx = settings.data.services.firstIndex(where: { $0.type == .openai && $0.baseURL.contains("deepseek") }) {
                settings.data.services[idx].apiKey = key
                settings.data.services[idx].enabled = true
            } else {
                var cfg = ServiceConfig.makeDefault(.openai)
                cfg.apiKey = key
                settings.data.services.append(cfg)
            }
        }
        settings.data.onboarded = true
        settings.saveNow()
        onDone()
    }
}
