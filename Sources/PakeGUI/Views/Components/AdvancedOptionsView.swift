import SwiftUI
import AppKit

struct AdvancedOptionsView: View {
    @Binding var config: PakeConfig

    var body: some View {
        Form {
            Section("窗口与交互行为") {
                LabeledContent {
                    InfoPopoverButton(
                        title: "关闭窗口时直接退出应用 (--hide-on-close false)",
                        message: "macOS 下 Pake 应用默认点击左上角红叉仅隐藏窗口，进程仍保留在 Dock 后台。开启此项后，点击红叉关闭窗口将直接退出应用实例。"
                    )
                } label: {
                    Toggle("关闭窗口时直接退出应用 (不驻留后台)", isOn: $config.exitOnClose)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "每次启动恢复初始打包网址 (--no-restore-last-url)",
                        message: "Pake 默认记住上次关闭前浏览的子页面。开启后，每次重新启动应用都会打开初始配置的网址，同时完整保留 Cookie 与登录状态。"
                    )
                } label: {
                    Toggle("每次启动恢复初始网址 (保留登录态)", isOn: $config.noRestoreLastUrl)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "启用 Cmd+F 页内查找栏 (--enable-find)",
                        message: "开启内置网页查找 UI，支持使用 Cmd+F / Cmd+G 在页面内搜索高亮文本，适合文档、知识库、代码仓等阅读型站点。"
                    )
                } label: {
                    Toggle("启用 Cmd+F 页内搜索查找栏", isOn: $config.enableFind)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "窗口始终置顶 (--always-on-top)",
                        message: "将应用窗口保持在桌面最顶层不被其他窗口遮挡，适合 AI 助手、词典翻译、监控仪表盘或便签类小窗工具。"
                    )
                } label: {
                    Toggle("窗口始终置顶 (悬浮顶层)", isOn: $config.alwaysOnTop)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "允许应用内开启多窗口 (--multi-window)",
                        message: "支持在同一个应用实例内打开并管理多个独立窗口（例如使用 Cmd+N 或页面打开新窗口），共享同一进程会话。"
                    )
                } label: {
                    Toggle("允许应用内开启多窗口 (--multi-window)", isOn: $config.multiWindow)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "允许应用多实例多开 (--multi-instance)",
                        message: "允许同时启动并运行该应用的多个独立进程实例，互不干扰。"
                    )
                } label: {
                    Toggle("允许应用多实例多开 (--multi-instance)", isOn: $config.multiInstance)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "强制所有链接在应用内打开 (--force-internal-navigation)",
                        message: "Pake 默认会将跨域外链交给系统默认浏览器打开。开启此项后，点击任何外部链接都将保留在当前 Pake 应用窗口内直接跳转浏览。"
                    )
                } label: {
                    Toggle("强制所有链接在应用内打开 (不跳出外部浏览器)", isOn: $config.forceInternalNavigation)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "标题栏显示原生前进/后退按钮 (--navigation-buttons)",
                        message: "Pake V3.22+ macOS 专属特性：在应用窗口标题栏左侧显示原生的后退与前进导航按钮，适合文档、知识库、社区论坛等需要频繁翻页的网页应用（建议配合标准标题栏使用）。"
                    )
                } label: {
                    Toggle("标题栏显示原生前进/后退按钮 (--navigation-buttons)", isOn: $config.navigationButtons)
                }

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
                        message: "适合音乐、播客或即时通讯类网页应用；开启后可在 macOS 顶部状态栏显示快捷托盘图标。"
                    )
                } label: {
                    Toggle("开启顶部菜单栏常驻 (系统托盘)", isOn: $config.showSystemTray)
                }

                LabeledContent("初始页面缩放比例") {
                    HStack(spacing: 10) {
                        Slider(
                            value: Binding(
                                get: { Double(config.zoom) },
                                set: { config.zoom = Int($0.rounded()) }
                            ),
                            in: 50...200,
                            step: 5
                        )
                        .frame(maxWidth: 160)

                        Text("\(config.zoom)%")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(config.zoom == 100 ? .secondary : Color.accentColor)
                            .frame(width: 44, alignment: .trailing)

                        HStack(spacing: 4) {
                            ForEach([80, 90, 100, 110, 125], id: \.self) { preset in
                                zoomPresetButton(preset)
                            }
                        }

                        InfoPopoverButton(
                            title: "初始页面缩放比例 (--zoom)",
                            message: "设置网页启动时的默认缩放比例（范围 50% ~ 200%）。紧凑小窗可设为 85%~90% 容纳更多内容，高分屏阅读可设为 110%~125%。"
                        )
                    }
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

                if let injectIssue = config.validateExternalInjectFile() {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(injectIssue.message)
                                .font(.caption.bold())
                                .foregroundStyle(.orange)
                            Text(injectIssue.hint)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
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

    private func zoomPresetButton(_ value: Int) -> some View {
        let isSelected = config.zoom == value
        return Button {
            config.zoom = value
        } label: {
            Text("\(value)%")
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(isSelected ? Color.accentColor.opacity(0.16) : Color(NSColor.controlBackgroundColor))
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.2), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
