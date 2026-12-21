import Foundation

public enum PakeTargetFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case dmg = "dmg"
    case app = "app"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dmg: return "DMG 安装包"
        case .app: return "独立 .app 格式"
        }
    }
}

public enum DmgBackgroundStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case pakeDefault = "pakeDefault"
    case modernLight = "modernLight"
    case darkMinimal = "darkMinimal"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pakeDefault: return "Pake 原生默认"
        case .modernLight: return "现代浅色极简"
        case .darkMinimal: return "极客深色沉浸"
        case .custom: return "自定义背景图"
        }
    }
}

public enum UserAgentPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case systemDefault = "默认系统原生 (推荐)"
    case chromeMac = "Chrome 桌面版 (macOS)"
    case safariMac = "Safari 桌面版 (macOS)"
    case custom = "自定义 User-Agent"

    public var id: String { rawValue }

    public static let chromeString = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    public static let safariString = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15"

    public static func matchPreset(for uaString: String?) -> UserAgentPreset {
        guard let ua = uaString?.trimmingCharacters(in: .whitespacesAndNewlines), !ua.isEmpty else {
            return .systemDefault
        }
        if ua == chromeString { return .chromeMac }
        if ua == safariString { return .safariMac }
        return .custom
    }
}

public enum InjectValidationIssue: Equatable, Sendable {
    case fileNotFound(path: String)
    case isDirectory(path: String)
    case unsupportedExtension(path: String)
    case containsComma(path: String)

    public var message: String {
        switch self {
        case .fileNotFound(let path):
            return "外部注入文件不存在: \(path)"
        case .isDirectory(let path):
            return "外部注入路径不能是目录: \(path)"
        case .unsupportedExtension(let path):
            return "外部注入文件仅支持小写 .css 或 .js 格式: \(URL(fileURLWithPath: path).lastPathComponent)"
        case .containsComma(let path):
            return "外部注入文件路径不能包含英文逗号 (,): \(URL(fileURLWithPath: path).lastPathComponent)"
        }
    }

    public var hint: String {
        switch self {
        case .fileNotFound:
            return "请在「高级与注入」页重新选择有效的 .css / .js 文件，或点击清除该项（Pake V3.20+ 会在注入文件缺失时直接中止构建）。"
        case .isDirectory:
            return "请选择具体的 .css 或 .js 文件，而非文件夹。"
        case .unsupportedExtension:
            return "Pake CLI 严格校验文件后缀为小写的 .css 或 .js，请修改文件扩展名或重新选择。"
        case .containsComma:
            return "Pake CLI 会按英文逗号拆分 --inject 参数列表，请重命名文件或移至不含逗号的目录。"
        }
    }
}

public struct PakeConfig: Equatable, Sendable, Codable {
    public static let fallbackPakeVersion = "3.23.0"
    public static let defaultInstallDirectory = "/Applications/Pake"

    public var url: String
    public var name: String
    public var appVersion: String
    public var iconPath: String?
    public var width: Int?
    public var height: Int?
    public var hideTitleBar: Bool
    public var darkMode: Bool
    public var outputApp: Bool
    public var outputDmg: Bool
    public var outputZip: Bool
    public var outputDir: URL
    public var verboseDebug: Bool

    // MARK: - 高级特性与网页注入
    public var showSystemTray: Bool
    public var startToTray: Bool
    public var systemTrayIconPath: String?
    public var newWindow: Bool
    public var exitOnClose: Bool
    public var noRestoreLastUrl: Bool
    public var enableFind: Bool
    public var alwaysOnTop: Bool
    public var multiInstance: Bool
    public var multiWindow: Bool
    public var forceInternalNavigation: Bool
    public var navigationButtons: Bool
    public var enableCamera: Bool
    public var enableMicrophone: Bool
    public var downloadDir: String?
    public var activationShortcut: String?
    public var zoom: Int
    public var userAgent: String?
    public var injectFilePath: String?
    public var customCss: String?
    public var isAdvancedExpanded: Bool

    // MARK: - 应用部署目录
    public var installDirectory: String

    // MARK: - DMG 个性化视觉定制
    public var dmgStyle: DmgBackgroundStyle
    public var customDmgBackgroundPath: String?
    public var dmgVolumeName: String?

    /// 是否至少选择了一种输出产物
    public var hasAnyOutputSelected: Bool {
        outputApp || outputDmg || outputZip
    }

    /// 是否需要生成分发包（DMG 或 ZIP）
    public var hasPackageOutput: Bool {
        outputDmg || outputZip
    }

    /// 是否需要由 PakeGUI 原生封装定制 DMG（自定义视觉主题或自定义卷标）
    public var needsCustomDmg: Bool {
        guard outputDmg else { return false }
        if dmgStyle != .pakeDefault { return true }
        if let vol = dmgVolumeName?.trimmingCharacters(in: .whitespacesAndNewlines), !vol.isEmpty {
            return true
        }
        return false
    }

    /// 传给 Pake CLI 的基础构建格式：仅当需要原生默认样式 DMG 时直出 dmg，其余统一极速出 app 再派生
    public var pakeCliTarget: PakeTargetFormat {
        (outputDmg && !needsCustomDmg) ? .dmg : .app
    }

    /// 是否应使用临时暂存目录运行 Pake 编译（避免在分发输出目录留下中间 .app 垃圾）
    public var usesStagingWorkingDirectory: Bool {
        pakeCliTarget == .app
    }

    /// 是否需要进入封装部署后处理阶段
    public var needsPostProcessing: Bool {
        outputApp || outputZip || needsCustomDmg
    }

    /// 已选产物的简短徽章文本列表
    public var outputBadgeLabels: [String] {
        var labels: [String] = []
        if outputApp { labels.append("APP") }
        if outputDmg { labels.append("DMG") }
        if outputZip { labels.append("ZIP") }
        return labels.isEmpty ? ["APP"] : labels
    }

    /// 兼容旧接口的展示字符串
    public var outputSummaryText: String {
        outputBadgeLabels.joined(separator: " · ")
    }

    public var hasCustomAdvancedSettings: Bool {
        showSystemTray ||
        startToTray ||
        (systemTrayIconPath?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
        !newWindow ||
        exitOnClose ||
        noRestoreLastUrl ||
        enableFind ||
        alwaysOnTop ||
        multiInstance ||
        multiWindow ||
        forceInternalNavigation ||
        navigationButtons ||
        enableCamera ||
        enableMicrophone ||
        (downloadDir?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
        (activationShortcut?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
        zoom != 100 ||
        (userAgent?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
        (injectFilePath?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ||
        (customCss?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
    }

    public init(
        url: String = "",
        name: String = "",
        appVersion: String = "",
        iconPath: String? = nil,
        width: Int? = 1200,
        height: Int? = 780,
        hideTitleBar: Bool = false,
        darkMode: Bool = false,
        outputApp: Bool = true,
        outputDmg: Bool = false,
        outputZip: Bool = false,
        outputDir: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads"),
        verboseDebug: Bool = true,
        showSystemTray: Bool = false,
        startToTray: Bool = false,
        systemTrayIconPath: String? = nil,
        newWindow: Bool = true,
        exitOnClose: Bool = false,
        noRestoreLastUrl: Bool = false,
        enableFind: Bool = false,
        alwaysOnTop: Bool = false,
        multiInstance: Bool = false,
        multiWindow: Bool = false,
        forceInternalNavigation: Bool = false,
        navigationButtons: Bool = false,
        enableCamera: Bool = false,
        enableMicrophone: Bool = false,
        downloadDir: String? = nil,
        activationShortcut: String? = nil,
        zoom: Int = 100,
        userAgent: String? = nil,
        injectFilePath: String? = nil,
        customCss: String? = nil,
        isAdvancedExpanded: Bool = false,
        installDirectory: String = "/Applications/Pake",
        dmgStyle: DmgBackgroundStyle = .pakeDefault,
        customDmgBackgroundPath: String? = nil,
        dmgVolumeName: String? = nil
    ) {
        self.url = url
        self.name = name
        self.appVersion = appVersion
        self.iconPath = iconPath
        self.width = width
        self.height = height
        self.hideTitleBar = hideTitleBar
        self.darkMode = darkMode
        self.outputApp = outputApp
        self.outputDmg = outputDmg
        self.outputZip = outputZip
        self.outputDir = outputDir
        self.verboseDebug = verboseDebug
        self.showSystemTray = showSystemTray
        self.startToTray = startToTray
        self.systemTrayIconPath = systemTrayIconPath
        self.newWindow = newWindow
        self.exitOnClose = exitOnClose
        self.noRestoreLastUrl = noRestoreLastUrl
        self.enableFind = enableFind
        self.alwaysOnTop = alwaysOnTop
        self.multiInstance = multiInstance
        self.multiWindow = multiWindow
        self.forceInternalNavigation = forceInternalNavigation
        self.navigationButtons = navigationButtons
        self.enableCamera = enableCamera
        self.enableMicrophone = enableMicrophone
        self.downloadDir = downloadDir
        self.activationShortcut = activationShortcut
        self.zoom = min(max(zoom, 50), 200)
        self.userAgent = userAgent
        self.injectFilePath = injectFilePath
        self.customCss = customCss
        self.isAdvancedExpanded = isAdvancedExpanded
        self.installDirectory = installDirectory
        self.dmgStyle = dmgStyle
        self.customDmgBackgroundPath = customDmgBackgroundPath
        self.dmgVolumeName = dmgVolumeName
    }

    private enum CodingKeys: String, CodingKey {
        case url, name, appVersion, iconPath, width, height
        case hideTitleBar, darkMode, outputApp, outputDmg, outputZip, outputDir, verboseDebug
        case showSystemTray, startToTray, systemTrayIconPath, newWindow, exitOnClose, noRestoreLastUrl, enableFind
        case alwaysOnTop, multiInstance, multiWindow, forceInternalNavigation, navigationButtons
        case enableCamera, enableMicrophone, downloadDir, activationShortcut
        case zoom, userAgent, injectFilePath, customCss, isAdvancedExpanded
        case installDirectory, dmgStyle, customDmgBackgroundPath, dmgVolumeName
        // 旧版 JSON 备份向后兼容字段（仅用于反序列化迁移）
        case targetFormat, autoInstall, generateZipArchive
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(url, forKey: .url)
        try c.encode(name, forKey: .name)
        try c.encode(appVersion, forKey: .appVersion)
        try c.encodeIfPresent(iconPath, forKey: .iconPath)
        try c.encodeIfPresent(width, forKey: .width)
        try c.encodeIfPresent(height, forKey: .height)
        try c.encode(hideTitleBar, forKey: .hideTitleBar)
        try c.encode(darkMode, forKey: .darkMode)
        try c.encode(outputApp, forKey: .outputApp)
        try c.encode(outputDmg, forKey: .outputDmg)
        try c.encode(outputZip, forKey: .outputZip)
        try c.encode(outputDir, forKey: .outputDir)
        try c.encode(verboseDebug, forKey: .verboseDebug)
        try c.encode(showSystemTray, forKey: .showSystemTray)
        try c.encode(startToTray, forKey: .startToTray)
        try c.encodeIfPresent(systemTrayIconPath, forKey: .systemTrayIconPath)
        try c.encode(newWindow, forKey: .newWindow)
        try c.encode(exitOnClose, forKey: .exitOnClose)
        try c.encode(noRestoreLastUrl, forKey: .noRestoreLastUrl)
        try c.encode(enableFind, forKey: .enableFind)
        try c.encode(alwaysOnTop, forKey: .alwaysOnTop)
        try c.encode(multiInstance, forKey: .multiInstance)
        try c.encode(multiWindow, forKey: .multiWindow)
        try c.encode(forceInternalNavigation, forKey: .forceInternalNavigation)
        try c.encode(navigationButtons, forKey: .navigationButtons)
        try c.encode(enableCamera, forKey: .enableCamera)
        try c.encode(enableMicrophone, forKey: .enableMicrophone)
        try c.encodeIfPresent(downloadDir, forKey: .downloadDir)
        try c.encodeIfPresent(activationShortcut, forKey: .activationShortcut)
        try c.encode(zoom, forKey: .zoom)
        try c.encodeIfPresent(userAgent, forKey: .userAgent)
        try c.encodeIfPresent(injectFilePath, forKey: .injectFilePath)
        try c.encodeIfPresent(customCss, forKey: .customCss)
        try c.encode(isAdvancedExpanded, forKey: .isAdvancedExpanded)
        try c.encode(installDirectory, forKey: .installDirectory)
        try c.encode(dmgStyle, forKey: .dmgStyle)
        try c.encodeIfPresent(customDmgBackgroundPath, forKey: .customDmgBackgroundPath)
        try c.encodeIfPresent(dmgVolumeName, forKey: .dmgVolumeName)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaultDownloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")

        self.url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion) ?? ""
        self.iconPath = try c.decodeIfPresent(String.self, forKey: .iconPath)
        self.width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 1200
        self.height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 780
        self.hideTitleBar = try c.decodeIfPresent(Bool.self, forKey: .hideTitleBar) ?? false
        self.darkMode = try c.decodeIfPresent(Bool.self, forKey: .darkMode) ?? false
        let decodedOutputDir = try c.decodeIfPresent(URL.self, forKey: .outputDir) ?? defaultDownloads
        self.outputDir = decodedOutputDir
        self.verboseDebug = try c.decodeIfPresent(Bool.self, forKey: .verboseDebug) ?? true
        self.showSystemTray = try c.decodeIfPresent(Bool.self, forKey: .showSystemTray) ?? false
        self.startToTray = try c.decodeIfPresent(Bool.self, forKey: .startToTray) ?? false
        self.systemTrayIconPath = try c.decodeIfPresent(String.self, forKey: .systemTrayIconPath)
        self.newWindow = try c.decodeIfPresent(Bool.self, forKey: .newWindow) ?? true
        self.exitOnClose = try c.decodeIfPresent(Bool.self, forKey: .exitOnClose) ?? false
        self.noRestoreLastUrl = try c.decodeIfPresent(Bool.self, forKey: .noRestoreLastUrl) ?? false
        self.enableFind = try c.decodeIfPresent(Bool.self, forKey: .enableFind) ?? false
        self.alwaysOnTop = try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? false
        self.multiInstance = try c.decodeIfPresent(Bool.self, forKey: .multiInstance) ?? false
        self.multiWindow = try c.decodeIfPresent(Bool.self, forKey: .multiWindow) ?? false
        self.forceInternalNavigation = try c.decodeIfPresent(Bool.self, forKey: .forceInternalNavigation) ?? false
        self.navigationButtons = try c.decodeIfPresent(Bool.self, forKey: .navigationButtons) ?? false
        self.enableCamera = try c.decodeIfPresent(Bool.self, forKey: .enableCamera) ?? false
        self.enableMicrophone = try c.decodeIfPresent(Bool.self, forKey: .enableMicrophone) ?? false
        self.downloadDir = try c.decodeIfPresent(String.self, forKey: .downloadDir)
        self.activationShortcut = try c.decodeIfPresent(String.self, forKey: .activationShortcut)
        let decodedZoom = try c.decodeIfPresent(Int.self, forKey: .zoom) ?? 100
        self.zoom = min(max(decodedZoom, 50), 200)
        self.userAgent = try c.decodeIfPresent(String.self, forKey: .userAgent)
        self.injectFilePath = try c.decodeIfPresent(String.self, forKey: .injectFilePath)
        self.customCss = try c.decodeIfPresent(String.self, forKey: .customCss)
        self.isAdvancedExpanded = try c.decodeIfPresent(Bool.self, forKey: .isAdvancedExpanded) ?? false
        self.dmgStyle = try c.decodeIfPresent(DmgBackgroundStyle.self, forKey: .dmgStyle) ?? .pakeDefault
        self.customDmgBackgroundPath = try c.decodeIfPresent(String.self, forKey: .customDmgBackgroundPath)
        self.dmgVolumeName = try c.decodeIfPresent(String.self, forKey: .dmgVolumeName)

        let decodedInstallDir = try c.decodeIfPresent(String.self, forKey: .installDirectory) ?? "/Applications/Pake"

        // 优先读取新版多选产物字段；若不存在则从旧版 targetFormat / autoInstall / generateZipArchive 无损迁移
        let newApp = try c.decodeIfPresent(Bool.self, forKey: .outputApp)
        let newDmg = try c.decodeIfPresent(Bool.self, forKey: .outputDmg)
        let newZip = try c.decodeIfPresent(Bool.self, forKey: .outputZip)
        if newApp != nil || newDmg != nil || newZip != nil {
            let resolvedApp = newApp ?? false
            let resolvedDmg = newDmg ?? false
            let resolvedZip = newZip ?? false
            if resolvedApp || resolvedDmg || resolvedZip {
                self.outputApp = resolvedApp
                self.outputDmg = resolvedDmg
                self.outputZip = resolvedZip
            } else {
                self.outputApp = true
                self.outputDmg = false
                self.outputZip = false
            }
            self.installDirectory = decodedInstallDir
        } else {
            let legacyFormat = try c.decodeIfPresent(PakeTargetFormat.self, forKey: .targetFormat) ?? .dmg
            let legacyAutoInstall = try c.decodeIfPresent(Bool.self, forKey: .autoInstall) ?? false
            let legacyZip = try c.decodeIfPresent(Bool.self, forKey: .generateZipArchive) ?? false

            self.outputApp = (legacyFormat == .app) || legacyAutoInstall
            self.outputDmg = (legacyFormat == .dmg)
            self.outputZip = legacyZip
            // 若旧配置仅选择了独立 .app 且未开自动安装，则沿用旧输出目录作为部署目录，保持原意图
            if legacyFormat == .app && !legacyAutoInstall {
                self.installDirectory = decodedOutputDir.path
            } else {
                self.installDirectory = decodedInstallDir
            }
        }
    }

    /// 获取最终生效的应用版本号（若未填写，默认回退至当前环境检测到的 Pake 版本）
    public func effectiveAppVersion(fallback: String? = nil) -> String {
        let trimmed = appVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let fb = fallback?.trimmingCharacters(in: .whitespacesAndNewlines), !fb.isEmpty {
            return fb
        }
        return Self.fallbackPakeVersion
    }

    /// 获取最终生效的 DMG 卷标名称（自动过滤纯空白字符串并回退至应用名）
    public func effectiveDmgVolumeName(fallback appBaseName: String) -> String {
        if let raw = dmgVolumeName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            return raw
        }
        return appBaseName
    }

    /// 构建传给 pake CLI 的命令行参数列表
    public func buildArguments(defaultVersion: String? = nil) -> [String] {
        var args: [String] = []

        let trimmedUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUrl.isEmpty {
            args.append(trimmedUrl)
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            args.append("--name")
            args.append(trimmedName)
        }

        // 应用版本号参数（支持自定义，默认使用系统检测到的 Pake 版本）
        let effectiveVer = effectiveAppVersion(fallback: defaultVersion)
        args.append("--app-version")
        args.append(effectiveVer)

        if let icon = iconPath?.trimmingCharacters(in: .whitespacesAndNewlines), !icon.isEmpty {
            // 校验文件是否存在：只有真实存在才传递 --icon；若不存在则不传递，让 Pake 自动抓取网站 Favicon，避免触发其内置兜底图标
            if FileManager.default.fileExists(atPath: icon) {
                args.append("--icon")
                args.append(icon)
            }
        }

        if let w = width, w > 0 {
            args.append("--width")
            args.append(String(w))
        }

        if let h = height, h > 0 {
            args.append("--height")
            args.append(String(h))
        }

        if hideTitleBar {
            args.append("--hide-title-bar")
        }

        if darkMode {
            args.append("--dark-mode")
        }

        // 高级特性：菜单栏托盘及其子选项
        if showSystemTray {
            args.append("--show-system-tray")
            if startToTray {
                args.append("--start-to-tray")
            }
            if let trayIcon = systemTrayIconPath?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trayIcon.isEmpty,
               FileManager.default.fileExists(atPath: trayIcon) {
                args.append("--system-tray-icon")
                args.append(trayIcon)
            }
        }

        // 高级特性：支持第三方 SSO 登录弹窗跨窗口
        if newWindow {
            args.append("--new-window")
        }

        // 高级特性：关闭窗口时直接退出应用实例（默认 false，不传则保持 macOS 原生隐藏到后台行为）
        if exitOnClose {
            args.append("--hide-on-close")
            args.append("false")
        }

        // 高级特性：每次启动恢复初始打包网址（保留 Cookie 与登录态）
        if noRestoreLastUrl {
            args.append("--no-restore-last-url")
        }

        // 高级特性：启用页内查找快捷键 (Cmd+F / Cmd+G)
        if enableFind {
            args.append("--enable-find")
        }

        // 高级特性：窗口始终置顶
        if alwaysOnTop {
            args.append("--always-on-top")
        }

        // 高级特性：允许应用多实例多开
        if multiInstance {
            args.append("--multi-instance")
        }

        // 高级特性：允许单应用内打开多窗口
        if multiWindow {
            args.append("--multi-window")
        }

        // 高级特性：强制所有链接在当前 Pake 窗口内打开（不唤醒外部默认浏览器）
        if forceInternalNavigation {
            args.append("--force-internal-navigation")
        }

        // 高级特性：在 macOS 标题栏显示原生前进/后退导航按钮（Pake V3.22+）
        if navigationButtons {
            args.append("--navigation-buttons")
        }

        // 高级特性：macOS 媒体权限（摄像头 / 麦克风）
        if enableCamera {
            args.append("--camera")
        }
        if enableMicrophone {
            args.append("--microphone")
        }

        // 高级特性：自定义应用下载目录
        if let dlDir = downloadDir?.trimmingCharacters(in: .whitespacesAndNewlines), !dlDir.isEmpty {
            args.append("--download-dir")
            args.append(dlDir)
        }

        // 高级特性：全局唤醒快捷键
        if let shortcut = activationShortcut?.trimmingCharacters(in: .whitespacesAndNewlines), !shortcut.isEmpty {
            args.append("--activation-shortcut")
            args.append(shortcut)
        }

        // 高级特性：初始页面缩放比例 (50~200%，默认 100% 不额外传参)
        let clampedZoom = min(max(zoom, 50), 200)
        if clampedZoom != 100 {
            args.append("--zoom")
            args.append(String(clampedZoom))
        }

        // 高级特性：自定义 User-Agent
        if let ua = userAgent?.trimmingCharacters(in: .whitespacesAndNewlines), !ua.isEmpty {
            args.append("--user-agent")
            args.append(ua)
        }

        // 高级特性：注入外部文件（仅在通过存在性、后缀与逗号校验时传入，防止 Pake V3.20+ 报错中止）
        if let file = injectFilePath?.trimmingCharacters(in: .whitespacesAndNewlines), !file.isEmpty {
            if validateExternalInjectFile() == nil {
                args.append("--inject")
                args.append(file)
            }
        }

        // 高级特性：注入快速自定义内联 CSS 片段（安全清洗文件名，仅在落盘成功后追加参数）
        if let cssFile = prepareInlineCssFile() {
            args.append("--inject")
            args.append(cssFile.path)
        }

        // 产物格式指定：仅当需要 Pake 原生默认 DMG 时直出 dmg；其余场景（仅 APP / ZIP / 定制 DMG）统一极速出 app 再由后处理派生
        args.append("--targets")
        args.append(pakeCliTarget.rawValue)

        // 必须开启 --json 模式以供自动化解析与禁止交互式提示
        args.append("--json")

        return args
    }

    /// 校验外部注入文件是否满足 Pake CLI（含 V3.20+ 严格模式）的要求
    public func validateExternalInjectFile() -> InjectValidationIssue? {
        guard let file = injectFilePath?.trimmingCharacters(in: .whitespacesAndNewlines), !file.isEmpty else {
            return nil
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: file, isDirectory: &isDir) else {
            return .fileNotFound(path: file)
        }
        if isDir.boolValue {
            return .isDirectory(path: file)
        }
        // Pake CLI 使用区分大小写的 endsWith('.css') || endsWith('.js')
        guard file.hasSuffix(".css") || file.hasSuffix(".js") else {
            return .unsupportedExtension(path: file)
        }
        // Pake CLI 会对 --inject 的值按英文逗号 split(',')
        if file.contains(",") {
            return .containsComma(path: file)
        }
        return nil
    }

    /// 生成安全合法的临时内联 CSS 文件并确认落盘存在
    public func prepareInlineCssFile() -> URL? {
        guard let css = customCss?.trimmingCharacters(in: .whitespacesAndNewlines), !css.isEmpty else {
            return nil
        }
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PakeGUI_Injections")
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let safeStem = Self.sanitizedTempFileStem(from: name)
            let hashHex = Self.fnv1aHex(css)
            let cssFile = tempDir.appendingPathComponent("\(safeStem)_\(hashHex).css")
            try css.write(to: cssFile, atomically: true, encoding: .utf8)
            guard FileManager.default.fileExists(atPath: cssFile.path) else {
                return nil
            }
            return cssFile
        } catch {
            return nil
        }
    }

    private static func sanitizedTempFileStem(from raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let scalars = raw.unicodeScalars.map { scalar -> Character in
            (scalar.isASCII && allowed.contains(scalar)) ? Character(scalar) : "_"
        }
        let collapsed = String(scalars)
            .replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        if collapsed.isEmpty {
            return "style"
        }
        return String(collapsed.prefix(32))
    }

    private static func fnv1aHex(_ string: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }
}
