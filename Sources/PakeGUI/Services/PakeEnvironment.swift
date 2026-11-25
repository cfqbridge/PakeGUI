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

    private static let searchPaths = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
        NSHomeDirectory() + "/.cargo/bin",
        NSHomeDirectory() + "/.npm-global/bin"
    ]

    public static var fullPathEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        let pathStr = searchPaths.joined(separator: ":")
        if let existing = env["PATH"] {
            env["PATH"] = "\(pathStr):\(existing)"
        } else {
            env["PATH"] = pathStr
        }
        return env
    }

    /// 定位二进制文件的绝对路径
    public static func findExecutable(_ name: String) -> String? {
        for dir in searchPaths {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent(name).path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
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
        let pakePath = findExecutable("pake")
        let nodePath = findExecutable("node")
        let cargoPath = findExecutable("cargo")
        let rustcPath = findExecutable("rustc")
        let brewPath = findExecutable("brew")

        let isNodeAvailable = nodePath != nil
        let isRustAvailable = cargoPath != nil || rustcPath != nil

        var pakeVersion: String? = nil
        var installSource: PakeInstallSource = .missing

        if let pake = pakePath {
            pakeVersion = await getCommandOutput(executable: pake, arguments: ["--version"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let resolved = URL(fileURLWithPath: pake).resolvingSymlinksInPath().path
            if resolved.contains("Cellar") || resolved.contains("homebrew") || resolved.contains("Homebrew") {
                installSource = .homebrew
            } else if resolved.contains("npm") || resolved.contains("node_modules") || resolved.contains(".npm-global") {
                installSource = .npm
            } else {
                installSource = .manual
            }
        }

        var nodeVersion: String? = nil
        if let node = nodePath {
            nodeVersion = await getCommandOutput(executable: node, arguments: ["--version"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var rustVersion: String? = nil
        if let cargo = cargoPath {
            let raw = await getCommandOutput(executable: cargo, arguments: ["--version"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let raw = raw {
                // e.g. cargo 1.99.1 (5f94df478 ...) -> 1.99.1
                let parts = raw.components(separatedBy: " ")
                if parts.count >= 2 {
                    rustVersion = parts[1]
                } else {
                    rustVersion = raw
                }
            }
        }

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
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = fullPathEnvironment

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = Pipe() // 忽略 stderr

                do {
                    try process.run()
                    process.waitUntilExit()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    let output = String(data: data, encoding: .utf8)
                    continuation.resume(returning: output)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
