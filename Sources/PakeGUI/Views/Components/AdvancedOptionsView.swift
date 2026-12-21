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

                if config.showSystemTray {
                    LabeledContent {
                        InfoPopoverButton(
                            title: "启动时最小化到托盘 (--start-to-tray)",
                            message: "应用启动时不弹出主窗口，直接静默驻留在顶部菜单栏托盘中，点击托盘图标或通过唤醒快捷键再呼出窗口。"
                        )
                    } label: {
                        Toggle("启动时最小化到系统托盘 (--start-to-tray)", isOn: $config.startToTray)
                    }

                    LabeledContent("自定义托盘图标") {
                        HStack(spacing: 8) {
                            Button {
                                chooseTrayIconFile()
                            } label: {
                                Label(config.systemTrayIconPath == nil ? "选择图标..." : "更换图标...", systemImage: "menubar.rectangle")
                            }

                            if let trayPath = config.systemTrayIconPath {
                                Text(URL(fileURLWithPath: trayPath).lastPathComponent)
                                    .font(.caption)
                                    .foregroundStyle(FileManager.default.fileExists(atPath: trayPath) ? Color.secondary : Color.orange)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Button(role: .destructive) {
                                    config.systemTrayIconPath = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Text("默认复用应用图标")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }

                            InfoPopoverButton(
                                title: "自定义托盘图标 (--system-tray-icon)",
                                message: "可选（Pake V3.23+ 已修复 macOS 自定义托盘图标打包与校验）。推荐使用 32×32 或 64×64 透明背景 PNG 图标；若文件失效将自动回退。"
                            )
                        }
                    }

                    if let trayPath = config.systemTrayIconPath, !trayPath.isEmpty, !FileManager.default.fileExists(atPath: trayPath) {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Text("指定的托盘图标文件不存在，构建时将自动忽略该项并回退为默认图标。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                LabeledContent("全局唤醒快捷键") {
                    HStack(spacing: 8) {
                        TextField("", text: Binding(
                            get: { config.activationShortcut ?? "" },
                            set: { config.activationShortcut = $0.isEmpty ? nil : $0 }
                        ), prompt: Text("留空禁用，如 CmdOrCtrl+Shift+P"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(maxWidth: 220)

                        Menu("预设") {
                            Button("CmdOrCtrl+Shift+P") { config.activationShortcut = "CmdOrCtrl+Shift+P" }
                            Button("CmdOrCtrl+Shift+K") { config.activationShortcut = "CmdOrCtrl+Shift+K" }
                            Button("Option+Space") { config.activationShortcut = "Option+Space" }
                            Button("CmdOrCtrl+Option+G") { config.activationShortcut = "CmdOrCtrl+Option+G" }
                            Divider()
                            Button("清除快捷键", role: .destructive) { config.activationShortcut = nil }
                        }
                        .menuStyle(.borderlessButton)
                        .font(.caption)
                        .fixedSize()

                        InfoPopoverButton(
                            title: "全局唤醒快捷键 (--activation-shortcut)",
                            message: "注册系统级快捷键随时唤出或隐藏该应用窗口（适合 AI 助手、词典、便签等高频工具）。使用 Tauri 快捷键语法，如 CmdOrCtrl+Shift+P、Option+Space。"
                        )
                    }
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

            Section("系统权限与下载目录") {
                LabeledContent {
                    InfoPopoverButton(
                        title: "允许访问摄像头 (--camera)",
                        message: "macOS 专属：在应用 Info.plist 中声明摄像头使用权限，适用于视频会议、扫码或支持视频通话的网页应用。"
                    )
                } label: {
                    Toggle("允许应用请求摄像头权限 (--camera)", isOn: $config.enableCamera)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "允许访问麦克风 (--microphone)",
                        message: "macOS 专属：在应用 Info.plist 中声明麦克风使用权限，适用于语音 AI（ChatGPT / Gemini 语音）、在线会议与语音输入类站点。"
                    )
                } label: {
                    Toggle("允许应用请求麦克风权限 (--microphone)", isOn: $config.enableMicrophone)
                }

                LabeledContent("应用默认下载目录") {
                    HStack(spacing: 8) {
                        TextField("", text: Binding(
                            get: { config.downloadDir ?? "" },
                            set: { config.downloadDir = $0.isEmpty ? nil : $0 }
                        ), prompt: Text("默认系统下载目录 (~/Downloads)"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))

                        Button("选择...") {
                            chooseDownloadDirectory()
                        }
                        .fixedSize()

                        if let dl = config.downloadDir, !dl.isEmpty {
                            Button(role: .destructive) {
                                config.downloadDir = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        InfoPopoverButton(
                            title: "应用默认下载目录 (--download-dir)",
                            message: "为该网页应用指定独立的文件下载保存目录（支持绝对路径或 ~/path）；留空则沿用 macOS 系统默认的「下载」目录。"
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

    private func chooseTrayIconFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .icns]
        panel.message = "请选择用于 macOS 菜单栏托盘的图标文件（推荐透明背景 PNG）"
        panel.prompt = "选取"

        if panel.runModal() == .OK, let url = panel.url {
            config.systemTrayIconPath = url.path
        }
    }

    private func chooseDownloadDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = "请选择该应用默认的文件下载保存目录"
        panel.prompt = "选择此目录"

        if let current = config.downloadDir?.trimmingCharacters(in: .whitespacesAndNewlines), !current.isEmpty {
            let expanded = (current as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        }

        if panel.runModal() == .OK, let url = panel.url {
            config.downloadDir = url.path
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
