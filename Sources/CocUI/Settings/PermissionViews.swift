import SwiftUI
import Combine
import CocSystem

// MARK: - 权限提示横幅

struct PermissionBanner: View {
    @State private var ax = Permissions.accessibilityGranted
    @State private var screen = Permissions.screenRecordingGranted
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if !ax || !screen {
                VStack(alignment: .leading, spacing: 10) {
                    Label("还有权限未生效", systemImage: "lock.shield.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    if !ax {
                        PermissionRow(title: "辅助功能", detail: "划词翻译、划词替换需要", accessibility: true)
                    }
                    if !screen {
                        PermissionRow(title: "屏幕录制", detail: "截图翻译、截图 OCR 需要", accessibility: false)
                    }
                    Text("如果系统设置里已经打开了 Coc 却仍显示未生效：说明那是旧版本留下的授权记录。点「重置授权」清除后，在弹出的系统设置里重新打开即可。屏幕录制开启后需重启 Coc。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.25)))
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
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("去开启") {
                if accessibility {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                } else {
                    Permissions.requestScreenRecording()
                    Permissions.openScreenRecordingSettings()
                }
            }
            Button("重置授权") { Permissions.resetAndRequest(accessibility: accessibility) }
                .help("清除系统里失效的旧授权记录，然后重新授权")
            if !accessibility {
                Button("重启生效") { Permissions.relaunch() }
                    .help("开启屏幕录制后需要重启 Coc")
            }
        }
        .controlSize(.small)
    }
}
