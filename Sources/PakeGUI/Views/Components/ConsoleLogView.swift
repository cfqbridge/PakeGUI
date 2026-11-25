import SwiftUI
import AppKit

struct ConsoleLogView: View {
    let logs: [String]
    let onClear: () -> Void
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(spacing: 0) {
            // 控制台栏目头
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                        Label("实时构建日志", systemImage: "terminal")
                            .font(.subheadline.bold())
                    }
                }
                .buttonStyle(.plain)

                if !logs.isEmpty {
                    Text("\(logs.count) 行")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15))
                        .clipShape(Capsule())
                }

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        PakeLogStore.shared.revealLogsInFinder(preferredChannel: .build)
                    } label: {
                        Label("日志目录", systemImage: "folder")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("构建日志已自动保存至 ~/Library/Logs/PakeGUI/，点击在访达中查看")

                    if isExpanded && !logs.isEmpty {
                        Button {
                            PakeLogStore.shared.exportLogs(logs)
                        } label: {
                            Label("导出", systemImage: "square.and.arrow.up")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("将当前控制台日志另存为 .log 文件")

                        Button {
                            copyLogsToClipboard()
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)

                        Button {
                            onClear()
                        } label: {
                            Label("清空", systemImage: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(NSColor.windowBackgroundColor))

            // 控制台日志内容区
            if isExpanded {
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            if logs.isEmpty {
                                Text("等待任务启动...")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 12)
                            } else {
                                ForEach(Array(logs.enumerated()), id: \.offset) { index, line in
                                    Text(line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(logColor(for: line))
                                        .textSelection(.enabled)
                                        .id(index)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 160)
                    .background(Color(NSColor.textBackgroundColor))
                    .onChange(of: logs.count) { _, newCount in
                        if newCount > 0 {
                            proxy.scrollTo(newCount - 1, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
        )
    }

    private func logColor(for line: String) -> Color {
        if line.contains("✔") || line.contains("成功") || line.contains("Success") {
            return .green
        } else if line.contains("✖") || line.contains("错误") || line.contains("error") || line.contains("Error") || line.contains("failed") {
            return .red
        } else if line.contains("warning") || line.contains("警告") {
            return .orange
        } else if line.hasPrefix("[PakeGUI]") {
            return .accentColor
        }
        return .primary
    }

    private func copyLogsToClipboard() {
        let text = logs.joined(separator: "\n")
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
