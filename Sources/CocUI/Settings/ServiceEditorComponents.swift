import SwiftUI

/// 支持明文/密文切换的 API Key 输入控件。
struct APIKeyField: View {
    @Binding var apiKey: String
    @State private var revealed = false

    var body: some View {
        HStack {
            Group {
                if revealed {
                    TextField("API Key", text: $apiKey)
                } else {
                    SecureField("API Key", text: $apiKey)
                }
            }
            Button { revealed.toggle() } label: {
                Image(systemName: revealed ? "eye.slash" : "eye")
            }
            .buttonStyle(.borderless)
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
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.system(size: 12, design: monospaced ? .monospaced : .default))
                .scrollContentBackground(.hidden)
                // 内容未超出时也会常驻一条空滚动条轨道，隐藏掉（仍可滚动）
                .scrollIndicators(.never)
                .padding(4)
                .frame(minHeight: height)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.1)))
        }
    }
}
