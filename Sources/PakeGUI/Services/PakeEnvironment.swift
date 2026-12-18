import Foundation

public enum PakeInstallSource: String, Sendable {
    case homebrew = "Homebrew"
    case npm = "npm 全局"
    case manual = "本地独立路径"
    case missing = "未安装"
}

public struct EnvironmentStatus: Equatable, Sendable {
    public let isPakeAvailable: Bool
    public let pakePath: String?
    public let pakeVersion: String?
    /// 上游综合最新版本（兼容旧字段，优先取各渠道中的最高版本）
    public let latestPakeVersion: String?
    /// npm 官方/镜像渠道最新版本
    public let latestNpmVersion: String?
    /// Homebrew 官方仓库 (homebrew-core) 最新稳定版本
    public let latestBrewVersion: String?
    /// 当前安装渠道是否存在可立即安装的更新
    public let hasUpdate: Bool
    public let installSource: PakeInstallSource

    public let isNodeAvailable: Bool
    public let nodePath: String?
    public let nodeVersion: String?

    public let isRustAvailable: Bool
    public let rustPath: String?
    public let rustVersion: String?

    public let isBrewAvailable: Bool
    public let brewPath: String?

    public let isCheckingUpdate: Bool

    public var isFullyReady: Bool {
        isPakeAvailable && isNodeAvailable && isRustAvailable
    }

    /// 根据当前 Pake CLI 版本推导所需的最低 Node.js 版本（Pake 3.21+ 要求 Node >= 22.12.0，旧版要求 >= 20.9.0）
    public var requiredNodeVersion: String {
        if let pakeVer = pakeVersion, !pakeVer.isEmpty,
           PakeEnvironment.isVersion(pakeVer, olderThan: "3.21.0") {
            return PakeEnvironment.minimumNodeVersionLegacy
        }
        return PakeEnvironment.minimumNodeVersionForPake321
    }

    /// 本地 Node.js 版本是否满足当前 Pake CLI 的最低要求
    public var isNodeVersionCompatible: Bool {
        guard isNodeAvailable else { return false }
        guard let nodeVer = nodeVersion, !nodeVer.isEmpty else { return true }
        return !PakeEnvironment.isVersion(nodeVer, olderThan: requiredNodeVersion)
    }

    /// Node.js 已安装但版本低于当前 Pake CLI 最低要求（触发黄灯提醒）
    public var hasNodeVersionWarning: Bool {
        isNodeAvailable && !isNodeVersionCompatible
    }

    /// Node.js 版本过低时的提醒文案
    public var nodeWarningMessage: String? {
        guard hasNodeVersionWarning else { return nil }
        let current = nodeVersion ?? "未知"
        let pakeLabel = pakeVersion.map { "v\($0)" } ?? "3.21+"
        return "当前 Node.js (\(current)) 低于 Pake \(pakeLabel) 要求的 v\(requiredNodeVersion)+，使用 npm/pnpm 渠道打包可能报错，建议升级 Node.js。"
    }

    /// 当前安装源对应的目标最新版本
    public var channelLatestVersion: String? {
        switch installSource {
        case .homebrew:
            return latestBrewVersion ?? latestNpmVersion
        case .npm, .manual, .missing:
            return latestNpmVersion ?? latestBrewVersion
        }
    }

    /// 上游其他渠道已有更新版本，但当前安装渠道尚未同步（例如 npm 已发版、Homebrew 还在打包同步中）
    public var hasUpstreamUpdateOnly: Bool {
        guard !hasUpdate,
              let local = pakeVersion,
              let upstream = latestPakeVersion else {
            return false
        }
        return PakeEnvironment.isVersion(local, olderThan: upstream)
    }

    /// 不同分发渠道的版本是否存在差异
    public var hasChannelVersionMismatch: Bool {
        guard let npmVer = latestNpmVersion, let brewVer = latestBrewVersion else {
            return false
        }
        return npmVer != brewVer
    }
}

public enum PakeEnvironment {
    public static let minimumNodeVersionForPake321 = "22.12.0"
    public static let minimumNodeVersionLegacy = "20.9.0"

    private static let staticFallbackSearchPaths: [String] = {
        let home = NSHomeDirectory()
        return [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            home + "/.cargo/bin",
            home + "/.npm-global/bin",
            home + "/Library/pnpm",
            home + "/.volta/bin",
            home + "/.fnm/current/bin",
            home + "/.nvm/current/bin",
            home + "/.asdf/shims",
            home + "/.local/share/mise/shims"
        ]
    }()

    /// 登录 Shell 环境探测结果缓存（兼容 nvm/fnm/volta/pnpm 与代理变量）
    private final class ShellEnvCache: @unchecked Sendable {
        static let shared = ShellEnvCache()
        private let lock = NSLock()
        private var hasProbed = false
        private var extraPaths: [String] = []
        private var proxyVars: [String: String] = [:]

        func snapshot() -> (hasProbed: Bool, extraPaths: [String], proxyVars: [String: String]) {
            lock.lock()
            defer { lock.unlock() }
            return (hasProbed, extraPaths, proxyVars)
        }

        func update(extraPaths: [String], proxyVars: [String: String]) {
            lock.lock()
            defer { lock.unlock() }
            self.hasProbed = true
            self.extraPaths = extraPaths
            self.proxyVars = proxyVars
        }
    }

    private static let proxyEnvKeys: Set<String> = [
        "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY",
        "http_proxy", "https_proxy", "all_proxy", "no_proxy"
    ]

    /// 异步探测用户登录 Shell 的 PATH 与代理环境变量（3 秒超时，仅首次执行并缓存）
    public static func warmShellEnvironmentIfNeeded() async {
        if ShellEnvCache.shared.snapshot().hasProbed { return }

        let shellPath = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let validShell = FileManager.default.isExecutableFile(atPath: shellPath) ? shellPath : "/bin/zsh"
        let probeCmd = "printf '__PAKEGUI_ENV_START__\\n'; /usr/bin/env; printf '__PAKEGUI_ENV_END__\\n'"

        let res = await ProcessRunner.run(
            executable: validShell,
            arguments: ["-lic", probeCmd],
            timeout: 3.0
        )

        guard res.exitCode == 0, !res.timedOut else {
            ShellEnvCache.shared.update(extraPaths: [], proxyVars: [:])
            return
        }

        let raw = res.stdoutString
        guard let startRange = raw.range(of: "__PAKEGUI_ENV_START__\n"),
              let endRange = raw.range(of: "__PAKEGUI_ENV_END__", range: startRange.upperBound..<raw.endIndex) else {
            ShellEnvCache.shared.update(extraPaths: [], proxyVars: [:])
            return
        }

        let block = String(raw[startRange.upperBound..<endRange.lowerBound])
        var probedPaths: [String] = []
        var probedProxies: [String: String] = [:]

        for line in block.split(whereSeparator: \.isNewline) {
            guard let eqIdx = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eqIdx])
            let val = String(line[line.index(after: eqIdx)...])
            if key == "PATH" {
                probedPaths = val.split(separator: ":").map(String.init).filter { !$0.isEmpty }
            } else if proxyEnvKeys.contains(key), !val.isEmpty {
                probedProxies[key] = val
            }
        }

        ShellEnvCache.shared.update(extraPaths: probedPaths, proxyVars: probedProxies)
    }

    private static var effectiveSearchPaths: [String] {
        let cached = ShellEnvCache.shared.snapshot()
        var seen = Set<String>()
        var merged: [String] = []
        // 优先使用登录 Shell 探测到的 PATH（确保 nvm/fnm/volta/pnpm 生效），再追加静态兜底路径
        for path in cached.extraPaths + staticFallbackSearchPaths {
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            merged.append(trimmed)
        }
        return merged
    }

    public static var fullPathEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        let cached = ShellEnvCache.shared.snapshot()
        for (k, v) in cached.proxyVars where env[k] == nil {
            env[k] = v
        }
        let pathStr = effectiveSearchPaths.joined(separator: ":")
        if let existing = env["PATH"], !existing.isEmpty {
            env["PATH"] = "\(pathStr):\(existing)"
        } else {
            env["PATH"] = pathStr
        }
        return env
    }

    /// 定位二进制文件的绝对路径
    public static func findExecutable(_ name: String) -> String? {
        for dir in effectiveSearchPaths {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name).path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// 根据解析符号链接后的可执行文件路径精确判断 Pake 安装来源
    public static func classifyInstallSource(resolvedPath: String) -> PakeInstallSource {
        // 先判 node_modules / npm / pnpm / nvm / volta / fnm，避免 Homebrew Node 下 npm i -g 被误判为 Homebrew formula
        if resolvedPath.contains("/node_modules/")
            || resolvedPath.contains(".npm-global")
            || resolvedPath.contains("/pnpm/")
            || resolvedPath.contains("/.nvm/")
            || resolvedPath.contains("/.volta/")
            || resolvedPath.contains("/.fnm/") {
            return .npm
        }
        if resolvedPath.contains("/Cellar/") {
            return .homebrew
        }
        return .manual
    }

    /// 版本号对比 (v1 < v2 返回 true)
    public static func isVersion(_ v1: String, olderThan v2: String) -> Bool {
        func parseVersion(_ str: String) -> [Int] {
            let clean = str.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let firstPart = clean.components(separatedBy: "-").first ?? clean
            return firstPart.split(separator: ".").compactMap { Int($0) }
        }
        let parts1 = parseVersion(v1)
        let parts2 = parseVersion(v2)
        let maxLen = max(parts1.count, parts2.count)
        for i in 0..<maxLen {
            let val1 = i < parts1.count ? parts1[i] : 0
            let val2 = i < parts2.count ? parts2[i] : 0
            if val1 < val2 { return true }
            if val1 > val2 { return false }
        }
        return false
    }

    /// 异步获取 npm 官方或镜像源的最新 pake-cli 版本号
    public static func fetchLatestPakeVersion() async -> String? {
        let endpoints = [
            "https://registry.npmmirror.com/pake-cli/latest",
            "https://registry.npmjs.org/pake-cli/latest"
        ]

        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 3.5
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let httpRes = response as? HTTPURLResponse, httpRes.statusCode == 200 {
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let version = json["version"] as? String {
                        return version.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
            } catch {
                continue
            }
        }
        return nil
    }

    /// 异步获取 Homebrew 官方仓库 (homebrew-core) 的最新稳定版本号
    public static func fetchLatestBrewVersion() async -> String? {
        guard let url = URL(string: "https://formulae.brew.sh/api/formula/pake.json") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3.5
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpRes = response as? HTTPURLResponse, httpRes.statusCode == 200 {
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let versions = json["versions"] as? [String: Any],
                   let stable = versions["stable"] as? String {
                    let trimmed = stable.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    private static func newerVersion(_ v1: String?, _ v2: String?) -> String? {
        switch (v1, v2) {
        case let (a?, b?):
            return isVersion(a, olderThan: b) ? b : a
        case let (a?, nil):
            return a
        case let (nil, b?):
            return b
        case (nil, nil):
            return nil
        }
    }

    /// 检测当前系统的 Pake CLI 及其工具链环境
    public static func detect(checkOnlineUpdate: Bool = true) async -> EnvironmentStatus {
        // 首次检测时探测用户登录 Shell PATH 与代理环境变量（3 秒超时，后续复用缓存）
        await warmShellEnvironmentIfNeeded()

        let pakePath = findExecutable("pake")
        let nodePath = findExecutable("node")
        let cargoPath = findExecutable("cargo")
        let rustcPath = findExecutable("rustc")
        let brewPath = findExecutable("brew")

        let isNodeAvailable = nodePath != nil
        let isRustAvailable = cargoPath != nil || rustcPath != nil

        var installSource: PakeInstallSource = .missing
        if let pake = pakePath {
            let resolved = URL(fileURLWithPath: pake).resolvingSymlinksInPath().path
            installSource = classifyInstallSource(resolvedPath: resolved)
        }

        // 并行获取各工具链版本（带 5 秒超时，防止单个工具卡死阻塞启动）
        async let pakeVerTask: String? = {
            guard let pake = pakePath else { return nil }
            return await getCommandOutput(executable: pake, arguments: ["--version"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }()
        async let nodeVerTask: String? = {
            guard let node = nodePath else { return nil }
            return await getCommandOutput(executable: node, arguments: ["--version"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }()
        async let rustVerTask: String? = {
            guard let cargo = cargoPath else { return nil }
            guard let raw = await getCommandOutput(executable: cargo, arguments: ["--version"])?
                .trimmingCharacters(in: .whitespacesAndNewlines) else {
                return nil
            }
            let parts = raw.components(separatedBy: " ")
            return parts.count >= 2 ? parts[1] : raw
        }()

        let pakeVersion = await pakeVerTask
        let nodeVersion = await nodeVerTask
        let rustVersion = await rustVerTask

        var latestNpmVersion: String? = nil
        var latestBrewVersion: String? = nil
        var latestVersion: String? = nil
        var hasUpdate = false
        if checkOnlineUpdate {
            async let npmTask = fetchLatestPakeVersion()
            async let brewTask = fetchLatestBrewVersion()
            latestNpmVersion = await npmTask
            latestBrewVersion = await brewTask
            latestVersion = newerVersion(latestNpmVersion, latestBrewVersion)

            let targetChannelLatest: String? = {
                switch installSource {
                case .homebrew:
                    return latestBrewVersion ?? latestNpmVersion
                case .npm, .manual, .missing:
                    return latestNpmVersion ?? latestBrewVersion
                }
            }()

            if let local = pakeVersion, let targetLatest = targetChannelLatest {
                hasUpdate = isVersion(local, olderThan: targetLatest)
            }
        }

        return EnvironmentStatus(
            isPakeAvailable: pakePath != nil,
            pakePath: pakePath,
            pakeVersion: pakeVersion,
            latestPakeVersion: latestVersion,
            latestNpmVersion: latestNpmVersion,
            latestBrewVersion: latestBrewVersion,
            hasUpdate: hasUpdate,
            installSource: installSource,
            isNodeAvailable: isNodeAvailable,
            nodePath: nodePath,
            nodeVersion: nodeVersion,
            isRustAvailable: isRustAvailable,
            rustPath: cargoPath ?? rustcPath,
            rustVersion: rustVersion,
            isBrewAvailable: brewPath != nil,
            brewPath: brewPath,
            isCheckingUpdate: false
        )
    }

    private static func getCommandOutput(executable: String, arguments: [String]) async -> String? {
        let res = await ProcessRunner.run(
            executable: executable,
            arguments: arguments,
            environment: fullPathEnvironment,
            timeout: 5.0
        )
        guard res.exitCode == 0, !res.timedOut else { return nil }
        return res.stdoutString
    }
}
