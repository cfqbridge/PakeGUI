import SwiftUI
import AppKit

struct AdvancedOptionsView: View {
    @Binding var config: PakeConfig

    var body: some View {
        Form {
            Section("窗口与后台行为") {
                LabeledContent {
                    InfoPopoverButton(
                        title: "第三方账号登录弹窗 (SSO)",
                        message: "推荐保持开启：允许 Google / GitHub / 飞书等第三方授权页面在新窗口正常弹出，避免登录流程被拦截。"
                    )
                } label: {
                    Toggle("支持第三方账号登录弹窗 (SSO)", isOn: $config.newWindow)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "顶部菜单栏常驻 (系统托盘)",
                        message: "适合音乐、播客或即时通讯类网页应用；开启后关闭主窗口，应用仍保留在顶部菜单栏图标中后台运行。"
                    )
                } label: {
                    Toggle("开启顶部菜单栏常驻 (系统托盘)", isOn: $config.showSystemTray)
                }
            }

            Section("浏览器标识 (User-Agent)") {
                LabeledContent("User-Agent 预设") {
                    HStack(spacing: 8) {
                        Picker("", selection: userAgentPresetBinding) {
                            ForEach(UserAgentPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(maxWidth: 240)

                        InfoPopoverButton(
                            title: "User-Agent 安全建议",
                            message: "绝大多数现代网站在「系统原生 (推荐)」下兼容性最佳。非标准或伪造的 UA 可能会触发网站的反爬机制、反复人机验证甚至返回 403，非必要建议保持默认。",
                            iconName: "exclamationmark.triangle",
                            tintColor: .orange
                        )
                    }
                }

                if currentPreset == .custom {
                    LabeledContent("自定义字符串") {
                        TextField("", text: Binding(
                            get: { config.userAgent ?? "" },
                            set: { config.userAgent = $0.isEmpty ? nil : $0 }
                        ), prompt: Text("输入自定义 User-Agent 字符串..."))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                    }
                }

                if currentPreset != .systemDefault {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Text("当前已覆盖默认 User-Agent，部分站点可能会触发人机验证或访问拦截。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("网页样式与脚本注入") {
                LabeledContent("外部注入文件") {
                    HStack(spacing: 8) {
                        Button {
                            chooseInjectFile()
                        } label: {
                            Label(config.injectFilePath == nil ? "选择 .css / .js..." : "更换文件...", systemImage: "doc.badge.plus")
                        }

                        if let filePath = config.injectFilePath {
                            Text(URL(fileURLWithPath: filePath).lastPathComponent)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Button(role: .destructive) {
                                config.injectFilePath = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("内联 CSS 样式片段 (可选)")
                            .font(.subheadline)

                        InfoPopoverButton(
                            title: "内联 CSS 注入说明",
                            message: "构建时将自动生成临时 CSS 文件并注入页面，适合隐藏广告横幅、调整阅读宽度或覆盖背景颜色。"
                        )

                        Spacer()

                        Menu("填入实用模板") {
                            Button("隐藏页面滚动条") {
                                appendCss("::-webkit-scrollbar { display: none !important; }")
                            }
                            Button("极简沉浸居中排版") {
                                appendCss("body { max-width: 960px !important; margin: 0 auto !important; }")
                            }
                            Button("轻度反转暗黑滤镜") {
                                appendCss("html { filter: invert(90%) hue-rotate(180deg) !important; background: #121212 !important; }")
                            }
                            Divider()
                            Button("清空 CSS", role: .destructive) {
                                config.customCss = nil
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .font(.caption)
                    }

                    TextEditor(text: Binding(
                        get: { config.customCss ?? "" },
                        set: { config.customCss = $0.isEmpty ? nil : $0 }
                    ))
                    .font(.system(size: 11.5, design: .monospaced))
                    .padding(6)
                    .frame(height: 96)
                    .background(Color(NSColor.textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
                }
            }
        }
        .formStyle(.grouped)
    }

    private var currentPreset: UserAgentPreset {
        UserAgentPreset.matchPreset(for: config.userAgent)
    }

    private var userAgentPresetBinding: Binding<UserAgentPreset> {
        Binding(
            get: {
                currentPreset
            },
            set: { newPreset in
                switch newPreset {
                case .systemDefault:
                    config.userAgent = nil
                case .chromeMac:
                    config.userAgent = UserAgentPreset.chromeString
                case .safariMac:
                    config.userAgent = UserAgentPreset.safariString
                case .custom:
                    if config.userAgent == nil || config.userAgent == UserAgentPreset.chromeString || config.userAgent == UserAgentPreset.safariString {
                        config.userAgent = ""
                    }
                }
            }
        )
    }

    private func chooseInjectFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.init(filenameExtension: "css")!, .init(filenameExtension: "js")!]
        panel.message = "请选择需要注入到网页中的 .css 或 .js 文件"
        panel.prompt = "选取"

        if panel.runModal() == .OK, let url = panel.url {
            config.injectFilePath = url.path
        }
    }

    private func appendCss(_ snippet: String) {
        if let existing = config.customCss, !existing.isEmpty {
            config.customCss = existing + "\n" + snippet
        } else {
            config.customCss = snippet
        }
    }
}
