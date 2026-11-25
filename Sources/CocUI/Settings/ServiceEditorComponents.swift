import SwiftUI

/// 支持明文/密文切换的 API Key 输入控件。
struct APIKeyField: View {
    @Binding var apiKey: String
    @State private var revealed = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if revealed {
                    TextField("", text: $apiKey, prompt: Text("sk-…"))
                } else {
                    SecureField("", text: $apiKey, prompt: Text("sk-…"))
                }
            }
            .textFieldStyle(.roundedBorder)

            Button {
                withAnimation(.easeOut(duration: 0.14)) { revealed.toggle() }
            } label: {
                Image(systemName: revealed ? "eye.slash" : "eye")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .help(revealed ? "隐藏密钥" : "显示密钥")
        }
    }
}

/// 提示词与 JSON 请求体的多行编辑器。
struct PromptTextArea: View {
    let title: String
    @Binding var text: String
    var height: CGFloat
    var monospaced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.system(size: 12, design: monospaced ? .monospaced : .default))
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .padding(6)
                .frame(minHeight: height)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.75)
                )
        }
    }
}
