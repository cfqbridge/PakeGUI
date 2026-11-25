import Foundation
import Combine

@MainActor
public final class PakeCliManager: ObservableObject {
    @Published public var isRunning: Bool = false
    @Published public var currentActionTitle: String = ""
    @Published public var consoleLogs: [String] = []
    @Published public var lastExitCode: Int32? = nil
    @Published public var successMessage: String? = nil
    @Published public var noticeMessage: String? = nil
    @Published public var errorMessage: String? = nil

    private var activeProcess: Process?

    public enum UpgradeMethod: String, CaseIterable, Identifiable {
        case homebrew = "Homebrew 升级 (推荐: brew upgrade pake)"
        case homebrewReinstall = "Homebrew 重新安装 / 修复 (brew reinstall pake)"
        case npm = "npm 全局安装 (npm install -g pake-cli@latest)"
        case pnpm = "pnpm 全局安装 (pnpm install -g pake-cli@latest)"

        public var id: String { rawValue }

        public var shortLabel: String {
            switch self {
            case .homebrew: return "Homebrew 升级"
            case .homebrewReinstall: return "Homebrew 重装修复"
            case .npm: return "npm 全局升级"
            case .pnpm: return "pnpm 全局升级"
            }
        }
    }

    public init() {}

    private func log(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let timestamp = formatter.string(from: Date())
        let formatted = "[\(timestamp)] \(message)"
        consoleLogs.append(formatted)
        PakeLogStore.shared.append(formatted, channel: .cli)
    }

    /// 执行指定的 CLI 维护动作
    public func executeUpgrade(method: UpgradeMethod, isolateHomebrew: Bool = false) async -> Bool {
        guard !isRunning else { return false }

        self.isRunning = true
        self.currentActionTitle = method.shortLabel
        self.consoleLogs.removeAll()
        self.lastExitCode = nil
        self.successMessage = nil
        self.noticeMessage = nil
        self.errorMessage = nil

        PakeLogStore.shared.appendSessionHeader(title: "CLI 维护: \(method.shortLabel)", channel: .cli)

        let executableName: String
        let arguments: [String]

        switch method {
        case .homebrew:
            executableName = "brew"
            arguments = ["upgrade", "--formula", "pake"]
        case .homebrewReinstall:
            executableName = "brew"
            arguments = ["reinstall", "--formula", "pake"]
        case .npm:
            executableName = "npm"
            arguments = ["install", "-g", "pake-cli@latest"]
        case .pnpm:
            executableName = "pnpm"
            arguments = ["install", "-g", "pake-cli@latest"]
        }

        guard let executablePath = PakeEnvironment.findExecutable(executableName) else {
            let err = "未在系统环境中找到 \(executableName) 执行文件，请确认是否已安装并在 PATH 中。"
            log("❌ \(err)")
            self.errorMessage = err
            self.isRunning = false
            return false
        }

        log("🚀 开始执行: \(executablePath) \(arguments.joined(separator: " "))")
        log("ℹ️ 正在调取系统包管理器更新 Pake CLI...")

        var processEnv = PakeEnvironment.fullPathEnvironment
        if executableName == "brew" {
            if isolateHomebrew {
                // 可选隔离模式：禁止 Homebrew 升级或重装时联动升级其他无关软件，并跳过全局旧版本清理
                processEnv["HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK"] = "1"
                processEnv["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"
                log("ℹ️ 已启用 Homebrew 隔离模式（HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1），仅更新 Pake，不联动升级其他无关 Brew 软件。")
            } else {
                log("ℹ️ 当前使用 Homebrew 默认更新策略（若共享底层依赖更新，可能会顺带升级关联的 Brew 软件）。")
            }
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.environment = processEnv

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        self.activeProcess = process

        // 异步读取 stdout
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            Task { @MainActor [weak self] in
                for line in lines {
                    self?.log("[STDOUT] \(line)")
                }
            }
        }

        // 异步读取 stderr
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            Task { @MainActor [weak self] in
                for line in lines {
                    self?.log("[STDERR] \(line)")
                }
            }
        }

        let (exitCode, remainingOut, remainingErr): (Int32, Data, Data) = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try process.run()
                    process.waitUntilExit()
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    errPipe.fileHandleForReading.readabilityHandler = nil
                    let tailOut = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let tailErr = errPipe.fileHandleForReading.readDataToEndOfFile()
                    continuation.resume(returning: (process.terminationStatus, tailOut, tailErr))
                } catch {
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    errPipe.fileHandleForReading.readabilityHandler = nil
                    continuation.resume(returning: (-1, Data(), Data()))
                }
            }
        }

        if !remainingOut.isEmpty, let text = String(data: remainingOut, encoding: .utf8) {
            for line in text.components(separatedBy: .newlines) where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                log("[STDOUT] \(line)")
            }
        }
        if !remainingErr.isEmpty, let text = String(data: remainingErr, encoding: .utf8) {
            for line in text.components(separatedBy: .newlines) where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                log("[STDERR] \(line)")
            }
        }

        self.activeProcess = nil
        self.lastExitCode = exitCode
        self.isRunning = false

        if exitCode == 0 {
            let brewAlreadyInstalled = (method == .homebrew) && consoleLogs.contains {
                $0.localizedCaseInsensitiveContains("already installed")
            }
            if brewAlreadyInstalled {
                log("ℹ️ Homebrew 仓库当前已是最新可用版本，未发生版本变更；不同包管理器渠道（Homebrew / npm）可能存在数小时的同步差异。")
                self.noticeMessage = "Homebrew 渠道当前已是最新，未发生版本变更（不同渠道可能存在数小时同步差异）。"
            } else {
                log("🎉 执行完成！命令退出码: 0")
                self.successMessage = "Pake CLI 维护升级成功！编译核心已刷新。"
            }
            return true
        } else {
            log("⚠️ 执行退出，退出码: \(exitCode)")
            self.errorMessage = "维护操作返回异常状态码 (\(exitCode))，请排查上方输出日志。"
            return false
        }
    }

    public func stop() {
        guard let p = activeProcess, p.isRunning else { return }
        log("⏹️ 用户主动终止了当前维护进程 (PID: \(p.processIdentifier))...")
        p.terminate()
    }
}
