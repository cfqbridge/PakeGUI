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

public struct PakeConfig: Equatable, Sendable, Codable {
    public var url: String
    public var name: String
    public var appVersion: String
    public var iconPath: String?
    public var width: Int?
    public var height: Int?
    public var hideTitleBar: Bool
    public var darkMode: Bool
    public var targetFormat: PakeTargetFormat
    public var outputDir: URL
    public var verboseDebug: Bool

    // MARK: - 高级特性与网页注入
    public var showSystemTray: Bool
    public var newWindow: Bool
    public var userAgent: String?
    public var injectFilePath: String?
    public var customCss: String?
    public var isAdvancedExpanded: Bool

    // MARK: - 部署归类与发布归档
    public var autoInstall: Bool
    public var installDirectory: String
    public var generateZipArchive: Bool

    // MARK: - DMG 个性化视觉定制
    public var dmgStyle: DmgBackgroundStyle
    public var customDmgBackgroundPath: String?
    public var dmgVolumeName: String?

    public var needsCustomDmg: Bool {
        if targetFormat != .dmg { return false }
        if dmgStyle != .pakeDefault { return true }
        if let vol = dmgVolumeName?.trimmingCharacters(in: .whitespacesAndNewlines), !vol.isEmpty {
            return true
        }
        return false
    }

    public var hasCustomAdvancedSettings: Bool {
        showSystemTray ||
        !newWindow ||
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
        targetFormat: PakeTargetFormat = .dmg,
        outputDir: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads"),
        verboseDebug: Bool = true,
        showSystemTray: Bool = false,
        newWindow: Bool = true,
        userAgent: String? = nil,
        injectFilePath: String? = nil,
        customCss: String? = nil,
        isAdvancedExpanded: Bool = false,
        autoInstall: Bool = false,
        installDirectory: String = "/Applications/Pake",
        generateZipArchive: Bool = false,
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
        self.targetFormat = targetFormat
        self.outputDir = outputDir
        self.verboseDebug = verboseDebug
        self.showSystemTray = showSystemTray
        self.newWindow = newWindow
        self.userAgent = userAgent
        self.injectFilePath = injectFilePath
        self.customCss = customCss
        self.isAdvancedExpanded = isAdvancedExpanded
        self.autoInstall = autoInstall
        self.installDirectory = installDirectory
        self.generateZipArchive = generateZipArchive
        self.dmgStyle = dmgStyle
        self.customDmgBackgroundPath = customDmgBackgroundPath
        self.dmgVolumeName = dmgVolumeName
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
        self.targetFormat = try c.decodeIfPresent(PakeTargetFormat.self, forKey: .targetFormat) ?? .dmg
        self.outputDir = try c.decodeIfPresent(URL.self, forKey: .outputDir) ?? defaultDownloads
        self.verboseDebug = try c.decodeIfPresent(Bool.self, forKey: .verboseDebug) ?? true
        self.showSystemTray = try c.decodeIfPresent(Bool.self, forKey: .showSystemTray) ?? false
        self.newWindow = try c.decodeIfPresent(Bool.self, forKey: .newWindow) ?? true
        self.userAgent = try c.decodeIfPresent(String.self, forKey: .userAgent)
        self.injectFilePath = try c.decodeIfPresent(String.self, forKey: .injectFilePath)
        self.customCss = try c.decodeIfPresent(String.self, forKey: .customCss)
        self.isAdvancedExpanded = try c.decodeIfPresent(Bool.self, forKey: .isAdvancedExpanded) ?? false
        self.autoInstall = try c.decodeIfPresent(Bool.self, forKey: .autoInstall) ?? false
        self.installDirectory = try c.decodeIfPresent(String.self, forKey: .installDirectory) ?? "/Applications/Pake"
        self.generateZipArchive = try c.decodeIfPresent(Bool.self, forKey: .generateZipArchive) ?? false
        self.dmgStyle = try c.decodeIfPresent(DmgBackgroundStyle.self, forKey: .dmgStyle) ?? .pakeDefault
        self.customDmgBackgroundPath = try c.decodeIfPresent(String.self, forKey: .customDmgBackgroundPath)
        self.dmgVolumeName = try c.decodeIfPresent(String.self, forKey: .dmgVolumeName)
    }

    /// 获取最终生效的应用版本号（若未填写，默认回退至当前环境检测到的 Pake 版本）
    public func effectiveAppVersion(fallback: String? = nil) -> String {
        let trimmed = appVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let fb = fallback?.trimmingCharacters(in: .whitespacesAndNewlines), !fb.isEmpty {
            return fb
        }
        return "3.18.0"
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

        // 高级特性：菜单栏托盘
        if showSystemTray {
            args.append("--show-system-tray")
        }

        // 高级特性：支持第三方 SSO 登录弹窗跨窗口
        if newWindow {
            args.append("--new-window")
        }

        // 高级特性：自定义 User-Agent
        if let ua = userAgent?.trimmingCharacters(in: .whitespacesAndNewlines), !ua.isEmpty {
            args.append("--user-agent")
            args.append(ua)
        }

        // 高级特性：注入外部文件
        if let file = injectFilePath?.trimmingCharacters(in: .whitespacesAndNewlines), !file.isEmpty {
            if FileManager.default.fileExists(atPath: file) {
                args.append("--inject")
                args.append(file)
            }
        }

        // 高级特性：注入快速自定义内联 CSS 片段
        if let css = customCss?.trimmingCharacters(in: .whitespacesAndNewlines), !css.isEmpty {
            let tempDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PakeGUI_Injections")
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let safeName = name.isEmpty ? "style" : name
            let cssFile = tempDir.appendingPathComponent("\(safeName)_\(abs(css.hashValue)).css")
            try? css.write(to: cssFile, atomically: true, encoding: .utf8)
            args.append("--inject")
            args.append(cssFile.path)
        }

        // 产物格式指定：若开启了自定义 DMG 视觉定制，则先让 Pake 极速生成 .app，再由 PakeGUI 原生封装定制 DMG
        args.append("--targets")
        args.append(needsCustomDmg ? PakeTargetFormat.app.rawValue : targetFormat.rawValue)

        // 必须开启 --json 模式以供自动化解析与禁止交互式提示
        args.append("--json")

        return args
    }
}
