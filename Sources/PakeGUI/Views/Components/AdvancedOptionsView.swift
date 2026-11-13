import SwiftUI
import AppKit

struct AdvancedOptionsView: View {
    @Binding var config: PakeConfig

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                // 折叠头部
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        config.isAdvancedExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: config.isAdvancedExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                        Label("高级选项与网页注入 (选填 / 默认已为最佳稳定性)", systemImage: "slider.horizontal.3")
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)

                        Spacer()

                        if hasActiveAdvancedSettings {
                            Text("已自定义")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15))
                                .foregroundStyle(Color.accentColor)
                                .clipShape(Capsule())
                        }
                    }
                }
                .buttonStyle(.plain)

                if config.isAdvancedExpanded {
                    Divider()

                    VStack(alignment: .leading, spacing: 18) {
                        // 子模块 1：窗口与登录交互增强
                        VStack(alignment: .leading, spacing: 10) {
                            Text("窗口与登录交互增强")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            VStack(alignment: .leading, spacing: 6) {
                                Toggle("支持第三方账号登录弹窗 (SSO)", isOn: $config.newWindow)
                                    .toggleStyle(.checkbox)
                                Text("💡 推荐开启：解决 Google / GitHub / 飞书等第三方账号登录在新窗口授权被拦截的顽疾。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 20)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Toggle("开启顶部菜单栏常驻 (系统托盘图标)", isOn: $config.showSystemTray)
                                    .toggleStyle(.checkbox)
                                Text("💡 适合音乐、播客或通讯类工具；开启后关闭主窗口应用依然在菜单栏后台常驻。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 20)
                            }
                        }

                        Divider()

                        // 子模块 2：浏览器标识 (User-Agent) 与安全护栏
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("浏览器标识 (User-Agent)")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }

                            HStack(spacing: 12) {
                                Picker("", selection: userAgentPresetBinding) {
                                    ForEach(UserAgentPreset.allCases) { preset in
                                        Text(preset.rawValue).tag(preset)
                                    }
                                }
                                .pickerStyle(.menu)
                                .frame(width: 240)

                                Spacer()
                            }

                            if currentPreset == .custom {
                                VStack(alignment: .leading, spacing: 4) {
                                    TextField("输入自定义 User-Agent 字符串...", text: Binding(
                                        get: { config.userAgent ?? "" },
                                        set: { config.userAgent = $0.isEmpty ? nil : $0 }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11, design: .monospaced))
                                }
                            }

                            // 教学与风险提示栏
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                Text("教学与安全建议：绝大多数现代网站在「系统原生 (推荐)」下兼容性最佳。非标准或伪造的 UA 可能会触发网站的反爬盾、要求反复做人机验证码，甚至报 403 无法访问；若非特定站点绕过需要，建议保持默认。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(8)
                            .background(Color.orange.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }

                        Divider()

                        // 子模块 3：自定义 CSS / JS 代码注入
                        VStack(alignment: .leading, spacing: 12) {
                            Text("网页样式与脚本注入")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            // 外部文件选取
                            HStack(spacing: 10) {
                                Button {
                                    chooseInjectFile()
                                } label: {
                                    Label(config.injectFilePath == nil ? "选择本地 .css / .js 文件..." : "更换注入文件...", systemImage: "doc.badge.plus")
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
                                        Image(systemName: "xmark.circle")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            // 内联 CSS 片段速写与教学模板
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("快速自定义内联 CSS (可选):")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)

                                    Spacer()

                                    // 教学预设按钮
                                    Menu("填入实用样式模板") {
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
                                    .font(.caption2)
                                }

                                TextEditor(text: Binding(
                                    get: { config.customCss ?? "" },
                                    set: { config.customCss = $0.isEmpty ? nil : $0 }
                                ))
                                .font(.system(size: 11, design: .monospaced))
                                .padding(4)
                                .frame(height: 70)
                                .background(Color(NSColor.textBackgroundColor))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
                                )

                                Text("💡 注入的样式代码在页面渲染时自动生效，可用于隐藏烦人横幅、去除多余按钮等。")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(8)
        }
    }

    private var hasActiveAdvancedSettings: Bool {
        config.showSystemTray ||
        !config.newWindow ||
        config.userAgent != nil ||
        config.injectFilePath != nil ||
        (config.customCss != nil && !config.customCss!.isEmpty)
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
