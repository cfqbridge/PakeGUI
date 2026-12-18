import SwiftUI
import AppKit

struct ConsoleLogView: View {
    @ObservedObject var logBuffer: PakeLogBuffer
    let onClear: () -> Void
    @Binding var isExpanded: Bool

    var body: some View {
        let entries = logBuffer.entries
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

                if !entries.isEmpty {
                    Text("\(entries.count) 行")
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

                    if isExpanded && !entries.isEmpty {
                        Button {
                            PakeLogStore.shared.exportLogs(logBuffer.allLines)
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
                            if entries.isEmpty {
                                Text("等待任务启动...")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 12)
                            } else {
                                ForEach(entries) { entry in
                                    Text(entry.text)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(entry.kind.color)
                                        .textSelection(.enabled)
                                        .id(entry.id)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 160)
                    .background(Color(NSColor.textBackgroundColor))
                    .onChange(of: entries.last?.id) { _, lastId in
                        if let lastId {
                            proxy.scrollTo(lastId, anchor: .bottom)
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

    private func copyLogsToClipboard() {
        let text = logBuffer.allLines.joined(separator: "\n")
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
