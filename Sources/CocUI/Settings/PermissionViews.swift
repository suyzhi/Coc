import SwiftUI
import Combine
import CocSystem

// MARK: - 权限提示卡片（温润琥珀玻璃警示风）

struct PermissionBanner: View {
    @State private var ax = Permissions.accessibilityGranted
    @State private var screen = Permissions.screenRecordingGranted
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if !ax || !screen {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text("还有权限未生效")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                    }

                    VStack(spacing: 8) {
                        if !ax {
                            PermissionRow(title: "辅助功能", detail: "划词翻译、划词替换需要", accessibility: true)
                        }
                        if !ax && !screen {
                            SettingsRowDivider(inset: 0)
                        }
                        if !screen {
                            PermissionRow(title: "屏幕录制", detail: "截图翻译、截图 OCR 需要", accessibility: false)
                        }
                    }

                    Text("若系统设置中已打开仍未生效，说明是旧版授权残留：点击「重置授权」清除后在弹出窗口重新开启即可；屏幕录制开启后需重启生效。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.75)
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: ax)
        .animation(.snappy, value: screen)
        .onReceive(timer) { _ in
            ax = Permissions.accessibilityGranted
            screen = Permissions.screenRecordingGranted
        }
    }
}

/// 一项权限的操作行：去开启 / 重置授权 / （屏幕录制）重启生效。
struct PermissionRow: View {
    let title: String
    let detail: String
    let accessibility: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            SettingsPillButton(title: "去开启", tint: .orange, prominent: true) {
                if accessibility {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                } else {
                    Permissions.requestScreenRecording()
                    Permissions.openScreenRecordingSettings()
                }
            }
            SettingsPillButton(title: "重置授权") {
                Permissions.resetAndRequest(accessibility: accessibility)
            }
            .help("清除系统里失效的旧授权记录，然后重新授权")
            if !accessibility {
                SettingsPillButton(title: "重启生效") {
                    Permissions.relaunch()
                }
                .help("开启屏幕录制后需要重启 Coc")
            }
        }
    }
}
