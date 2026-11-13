import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DmgCustomizationView: View {
    @Binding var config: PakeConfig

    private var displayAppName: String {
        let trimmed = config.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "MyApp" : trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("DMG 安装窗口视觉风格:")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                if config.dmgStyle != .pakeDefault {
                    Text("Retina 128px 图标排版")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14))
                        .foregroundStyle(Color.accentColor)
                        .clipShape(Capsule())
                }
            }

            // 风格选择胶囊组
            Picker("", selection: $config.dmgStyle) {
                ForEach(DmgBackgroundStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }
            .pickerStyle(.segmented)

            // 实时迷你预览 + 详细配置
            if config.dmgStyle != .pakeDefault {
                HStack(alignment: .top, spacing: 14) {
                    // 迷你 DMG 窗口实时预览 (680:420 等比缩放为 220x136)
                    dmgMiniPreview
                        .frame(width: 220, height: 136)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)

                    VStack(alignment: .leading, spacing: 10) {
                        // 自定义背景图选择
                        if config.dmgStyle == .custom {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("自定义背景图片 (推荐 1360×840 PNG):")
                                    .font(.caption.bold())

                                HStack(spacing: 6) {
                                    Button("选择图片...") {
                                        pickCustomBackground()
                                    }
                                    .controlSize(.small)

                                    if config.customDmgBackgroundPath != nil {
                                        Button("清除") {
                                            config.customDmgBackgroundPath = nil
                                        }
                                        .controlSize(.small)
                                        .foregroundStyle(.red)
                                    }
                                }

                                if let path = config.customDmgBackgroundPath, !path.isEmpty {
                                    Text(URL(fileURLWithPath: path).lastPathComponent)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                } else {
                                    Text("未选择图片，将暂用浅色预设兜底")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                }
                            }
                        }

                        // 自定义挂载卷标名
                        VStack(alignment: .leading, spacing: 4) {
                            Text("DMG 挂载卷标名 (选填):")
                                .font(.caption.bold())
                            TextField(
                                displayAppName,
                                text: Binding(
                                    get: { config.dmgVolumeName ?? "" },
                                    set: { config.dmgVolumeName = $0.isEmpty ? nil : $0 }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                        }

                        Text("💡 首次生成定制 DMG 时，macOS 会请求一次「控制 Finder」权限用于写入图标排版，点击允许即可。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    // MARK: - 实时迷你预览图
    @ViewBuilder
    private var dmgMiniPreview: some View {
        ZStack {
            // 背景层
            previewBackground

            VStack(spacing: 6) {
                // 模拟 macOS 标题栏点缀
                HStack(spacing: 4) {
                    Circle().fill(Color.red.opacity(0.75)).frame(width: 6, height: 6)
                    Circle().fill(Color.yellow.opacity(0.75)).frame(width: 6, height: 6)
                    Circle().fill(Color.green.opacity(0.75)).frame(width: 6, height: 6)
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.top, 6)

                if config.dmgStyle != .custom || config.customDmgBackgroundPath == nil {
                    Text("Drag \(displayAppName) to Applications")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(config.dmgStyle == .darkMinimal ? Color.white : Color(red: 0.12, green: 0.16, blue: 0.23))
                        .lineLimit(1)
                        .padding(.top, 2)
                } else {
                    Spacer().frame(height: 12)
                }

                Spacer()

                // 左右图标与箭头
                HStack(spacing: 18) {
                    VStack(spacing: 3) {
                        appPreviewIcon
                        Text("\(displayAppName).app")
                            .font(.system(size: 7))
                            .foregroundStyle(config.dmgStyle == .darkMinimal ? Color.white.opacity(0.85) : Color.primary)
                            .lineLimit(1)
                    }
                    .frame(width: 58)

                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(config.dmgStyle == .darkMinimal ? Color.cyan : Color.secondary)

                    VStack(spacing: 3) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.blue.opacity(0.85))
                        Text("Applications")
                            .font(.system(size: 7))
                            .foregroundStyle(config.dmgStyle == .darkMinimal ? Color.white.opacity(0.85) : Color.primary)
                    }
                    .frame(width: 58)
                }
                .padding(.bottom, 18)
            }
        }
    }

    @ViewBuilder
    private var previewBackground: some View {
        switch config.dmgStyle {
        case .pakeDefault:
            Color(red: 0.96, green: 0.95, blue: 0.89)
        case .modernLight:
            LinearGradient(
                colors: [Color(red: 0.97, green: 0.98, blue: 0.99), Color(red: 0.89, green: 0.91, blue: 0.94)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .darkMinimal:
            LinearGradient(
                colors: [Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.12, green: 0.16, blue: 0.24)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .custom:
            if let path = config.customDmgBackgroundPath,
               let img = NSImage(contentsOfFile: path) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(
                    colors: [Color(red: 0.97, green: 0.98, blue: 0.99), Color(red: 0.89, green: 0.91, blue: 0.94)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    @ViewBuilder
    private var appPreviewIcon: some View {
        if let iconPath = config.iconPath,
           FileManager.default.fileExists(atPath: iconPath),
           let nsImg = NSImage(contentsOfFile: iconPath) {
            Image(nsImage: nsImg)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.accentColor.opacity(0.2))
                .frame(width: 30, height: 30)
                .overlay(
                    Image(systemName: "app.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.accentColor)
                )
        }
    }

    private func pickCustomBackground() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg]
        panel.prompt = "选择背景图"
        if panel.runModal() == .OK, let url = panel.url {
            config.customDmgBackgroundPath = url.path
        }
    }
}
