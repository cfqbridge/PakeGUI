import SwiftUI
import AppKit

struct IconPickerView: View {
    @Binding var iconPath: String?

    private var trimmedPath: String? {
        guard let path = iconPath?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
            return nil
        }
        return path
    }

    private var isFileMissing: Bool {
        guard let path = trimmedPath else { return false }
        return !FileManager.default.fileExists(atPath: path)
    }

    var body: some View {
        HStack(spacing: 16) {
            // 图标预览框
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor))
                    .frame(width: 54, height: 54)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isFileMissing ? Color.orange : Color.secondary.opacity(0.2), lineWidth: isFileMissing ? 1.5 : 1)
                    )

                if let path = trimmedPath, let image = NSImage(contentsOfFile: path) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else if isFileMissing {
                    VStack(spacing: 2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(.orange)
                        Text("失效")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.orange)
                    }
                } else {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 24))
                        .foregroundStyle(.tertiary)
                }
            }

            // 描述与选择按钮
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Button {
                        chooseIconFile()
                    } label: {
                        Label(iconPath == nil ? "选择图标..." : "更换图标...", systemImage: "photo.badge.plus")
                    }

                    if iconPath != nil {
                        Button(role: .destructive) {
                            iconPath = nil
                        } label: {
                            Text("清除")
                        }
                    }

                    InfoPopoverButton(
                        title: "应用图标说明",
                        message: "支持 .icns、.png、.ico 格式图标。留空或路径失效时，构建过程将自动尝试抓取目标网站的 Favicon。"
                    )
                }

                if isFileMissing, let path = trimmedPath {
                    Text("⚠️ 图标文件不存在: \(URL(fileURLWithPath: path).lastPathComponent)（构建时将自动回退抓取 Favicon）")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if let path = trimmedPath {
                    Text(URL(fileURLWithPath: path).lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("未指定图标（自动抓取网站 Favicon）")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()
        }
    }

    private func chooseIconFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.icns, .png, .ico, .image]
        panel.message = "请选择应用图标"
        panel.prompt = "选择"

        if panel.runModal() == .OK, let selectedURL = panel.url {
            iconPath = selectedURL.path
        }
    }
}
