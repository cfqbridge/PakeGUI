import SwiftUI

struct BatchImportSheetView: View {
    @Binding var isPresented: Bool
    @Binding var inputText: String
    let onImport: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("导入任务清单 / 网址", systemImage: "square.and.arrow.down")
                    .font(.headline)
                Spacer()
                Button {
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text("支持直接粘贴 **导出的 JSON 备份数据** 或 **每行一个网页 URL**（系统将自动识别）：")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $inputText)
                .font(.system(size: 12, design: .monospaced))
                .padding(6)
                .background(Color(NSColor.textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                )
                .frame(minHeight: 180)

            HStack {
                Button("填充常用网址示例") {
                    inputText = """
https://github.com
https://notion.so
https://linear.app
https://v2ex.com
"""
                }
                .buttonStyle(.link)
                .font(.caption)

                Spacer()

                Button("取消") {
                    isPresented = false
                }

                Button("确认导入") {
                    onImport()
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500, height: 340)
    }
}
