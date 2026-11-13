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
    public let latestPakeVersion: String?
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
}

public enum PakeEnvironment {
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

        var latestVersion: String? = nil
        var hasUpdate = false
        if checkOnlineUpdate {
            latestVersion = await fetchLatestPakeVersion()
            if let local = pakeVersion, let latest = latestVersion {
                hasUpdate = isVersion(local, olderThan: latest)
            }
        }

        return EnvironmentStatus(
            isPakeAvailable: pakePath != nil,
            pakePath: pakePath,
            pakeVersion: pakeVersion,
            latestPakeVersion: latestVersion,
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
