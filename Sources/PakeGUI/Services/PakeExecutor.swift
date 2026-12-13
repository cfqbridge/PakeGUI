import Foundation
import Combine

public enum BuildStage: Int, CaseIterable, Sendable, Equatable {
    case preparing = 0
    case compiling = 1
    case postProcessing = 2
    case completed = 3

    public var title: String {
        switch self {
        case .preparing: return "环境校验"
        case .compiling: return "Pake 编译"
        case .postProcessing: return "封装部署"
        case .completed: return "全部就绪"
        }
    }
}

@MainActor
public final class PakeExecutor: ObservableObject {
    public enum BuildStatus: Equatable {
        case idle
        case running
        case success(outputs: [PakeOutputItem])
        case failure(message: String, hint: String?)
    }

    @Published public private(set) var status: BuildStatus = .idle
    @Published public private(set) var logs: [String] = []

    public var isRunning: Bool {
        if case .running = status { return true }
        return false
    }

    /// 外部日志监听器（可供批量打包任务收集特定任务的实时日志）
    public var onLogLine: ((String) -> Void)?

    /// 构建阶段变化回调
    public var onStageChange: ((BuildStage, String) -> Void)?

    private var activeProcess: Process?
    private var stdoutData = Data()
    private var stderrResidual = ""
    private var startTime: Date?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    public init() {}

    /// 清空日志
    public func clearLogs() {
        logs.removeAll()
    }

    /// 终止当前运行中的打包进程
    public func terminate() {
        guard let process = activeProcess, process.isRunning else { return }
        log("[PakeGUI] ⚠️ 收到用户中止指令，正在强制终止打包进程 (PID: \(process.processIdentifier))...")
        process.terminate()
    }

    /// 触发 Pake 构建任务
    public func run(config: PakeConfig, workingDirectory: URL? = nil) async -> Result<[PakeOutputItem], Error> {
        // 防并发检查
        guard !isRunning else {
            let error = NSError(domain: "PakeExecutor", code: -1, userInfo: [NSLocalizedDescriptionKey: "已有打包任务正在运行中，请勿重复提交"])
            return .failure(error)
        }

        self.startTime = Date()
        onStageChange?(.preparing, "正在检测工具链与生成参数...")

        // 详细调试日志头
        if config.verboseDebug {
            log("[DEBUG] ========== PakeGUI 任务调试开始 ==========")
            log("[DEBUG] 时间戳: \(Self.timeFormatter.string(from: Date()))")
        }

        // 环境检测（构建前无需联网检查更新，避免网络波动拖慢启动）
        let envStatus = await PakeEnvironment.detect(checkOnlineUpdate: false)
        if config.verboseDebug {
            log("[DEBUG] [环境检查] Pake路径: \(envStatus.pakePath ?? "未找到") | 版本: \(envStatus.pakeVersion ?? "未知")")
            log("[DEBUG] [环境检查] Node就绪: \(envStatus.isNodeAvailable) (\(envStatus.nodeVersion ?? "未知")) | Rust/Cargo就绪: \(envStatus.isRustAvailable) (\(envStatus.rustVersion ?? "未知"))")
        }

        guard let pakeExecutable = envStatus.pakePath else {
            let msg = "未在系统中检测到 Pake CLI。请先通过终端执行 `npm install -g pake-cli` 或通过 Homebrew 安装。"
            let hint = "可通过终端执行：/opt/homebrew/bin/npm install -g pake-cli"
            self.status = .failure(message: msg, hint: hint)
            log("[错误] \(msg)")
            return .failure(makeError(code: 4, message: msg, hint: hint))
        }

        // 校验输入
        let trimmedUrl = config.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedUrl.isEmpty {
            let msg = "目标 URL 不能为空"
            let hint = "请输入合法的网页 URL，例如 https://github.com"
            self.status = .failure(message: msg, hint: hint)
            return .failure(makeError(code: 2, message: msg, hint: hint))
        }

        if !config.hasAnyOutputSelected {
            let msg = "未选择任何输出产物"
            let hint = "请在「输出与部署」页至少勾选一种产物格式（.app / .dmg / .zip）。"
            self.status = .failure(message: msg, hint: hint)
            log("[错误] ❌ \(msg)")
            return .failure(makeError(code: 2, message: msg, hint: hint))
        }

        // 前置校验外部 --inject 文件（兼容 Pake V3.20+ 严格校验，避免触发构建中断或静默丢失配置）
        if let injectIssue = config.validateExternalInjectFile() {
            self.status = .failure(message: injectIssue.message, hint: injectIssue.hint)
            log("[错误] ❌ \(injectIssue.message)")
            log("[提示] 💡 \(injectIssue.hint)")
            return .failure(makeError(code: 2, message: injectIssue.message, hint: injectIssue.hint))
        }

        // 若填写了内联 CSS，先验证临时文件可正常落盘
        if let css = config.customCss?.trimmingCharacters(in: .whitespacesAndNewlines), !css.isEmpty {
            if config.prepareInlineCssFile() == nil {
                let msg = "无法写入内联 CSS 临时注入文件"
                let hint = "请检查系统临时目录写入权限或磁盘空间后重试。"
                self.status = .failure(message: msg, hint: hint)
                log("[错误] ❌ \(msg)")
                log("[提示] 💡 \(hint)")
                return .failure(makeError(code: 2, message: msg, hint: hint))
            }
        }

        self.status = .running
        self.clearLogs()
        self.stdoutData.removeAll()
        self.stderrResidual = ""

        let effectiveWorkingDir = workingDirectory ?? config.outputDir
        let effectiveVersion = config.effectiveAppVersion(fallback: envStatus.pakeVersion)
        let args = config.buildArguments(defaultVersion: envStatus.pakeVersion)
        log("[PakeGUI] 启动打包任务: \(pakeExecutable) " + args.joined(separator: " "))
        log("[PakeGUI] 目标应用版本: v\(effectiveVersion) (Pake引擎: \(envStatus.pakeVersion ?? "未知"))")
        log("[PakeGUI] 目标产物组合: \(config.outputSummaryText)")
        if config.outputApp {
            log("[PakeGUI] 应用 (.app) 部署目录: \(config.installDirectory)")
        }
        if config.hasPackageOutput {
            log("[PakeGUI] 分发包输出目录: \(config.outputDir.path)")
        }

        if let nodeWarning = envStatus.nodeWarningMessage {
            log("[警告] ⚠️ \(nodeWarning)")
        }

        if let icon = config.iconPath?.trimmingCharacters(in: .whitespacesAndNewlines), !icon.isEmpty {
            if !FileManager.default.fileExists(atPath: icon) {
                log("[警告] ⚠️ 检测到指定的图标文件不存在: \(icon)")
                log("[提示] 💡 PakeGUI 已自动过滤无效 --icon 参数，由 Pake 自动抓取网站 Favicon，避免退化为内置默认图标。")
            }
        }

        if config.verboseDebug {
            log("[DEBUG] [参数列表] count=\(args.count): \(args)")
            log("[DEBUG] [实际编译工作目录] \(effectiveWorkingDir.path)")
            let pathEnv = PakeEnvironment.fullPathEnvironment["PATH"] ?? ""
            log("[DEBUG] [进程PATH环境变量] \(pathEnv)")
        }

        // 确保编译工作目录存在
        try? FileManager.default.createDirectory(at: effectiveWorkingDir, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: pakeExecutable)
        process.arguments = args
        process.environment = PakeEnvironment.fullPathEnvironment
        process.currentDirectoryURL = effectiveWorkingDir

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        self.activeProcess = process

        // 异步流式监听 stderr
        stderrPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor [weak self] in
                self?.handleStderrChunk(text)
            }
        }

        // 异步监听 stdout
        stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { @MainActor [weak self] in
                self?.stdoutData.append(data)
            }
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                do {
                    try process.run()
                    let pid = process.processIdentifier

                    Task { @MainActor [weak self] in
                        self?.onStageChange?(.compiling, "正在运行 Pake CLI 编译应用...")
                        if config.verboseDebug {
                            self?.log("[DEBUG] [进程启动成功] PID: \(pid)")
                        }
                    }

                    process.waitUntilExit()

                    // 清除 handle 避免泄漏
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil

                    // 读取剩余数据
                    let remainingStdout = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    let remainingStderr = stderrPipe.fileHandleForReading.readDataToEndOfFile()

                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        if !remainingStderr.isEmpty, let text = String(data: remainingStderr, encoding: .utf8) {
                            self.handleStderrChunk(text)
                        }
                        if !self.stderrResidual.isEmpty {
                            self.log(self.stderrResidual)
                            self.stderrResidual = ""
                        }
                        if !remainingStdout.isEmpty {
                            self.stdoutData.append(remainingStdout)
                        }

                        let result = self.finalizeProcessExecution(config: config, exitCode: process.terminationStatus)
                        self.activeProcess = nil
                        continuation.resume(returning: result)
                    }
                } catch {
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil

                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        self.activeProcess = nil
                        let msg = "启动 Pake 进程失败: \(error.localizedDescription)"
                        self.status = .failure(message: msg, hint: "请检查系统权限或 Pake 路径")
                        self.log("[错误] \(msg)")
                        if config.verboseDebug {
                            self.log("[DEBUG] [异常堆栈] \(error)")
                        }
                        continuation.resume(returning: .failure(error))
                    }
                }
            }
        }
    }

    private func handleStderrChunk(_ text: String) {
        let combined = stderrResidual + text
        let lines = combined.components(separatedBy: "\n")
        if combined.hasSuffix("\n") {
            stderrResidual = ""
            for line in lines where !line.isEmpty {
                log(line)
                updateStageHintIfRelevant(from: line)
            }
        } else {
            stderrResidual = lines.last ?? ""
            for line in lines.dropLast() where !line.isEmpty {
                log(line)
                updateStageHintIfRelevant(from: line)
            }
        }
    }

    private func updateStageHintIfRelevant(from line: String) {
        let lower = line.lowercased()
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 120 else { return }
        if lower.contains("bundling") || lower.contains("package") || lower.contains("dmg") {
            onStageChange?(.compiling, "正在打包应用产物...")
        } else if lower.contains("compiling") || lower.contains("building") {
            onStageChange?(.compiling, "正在编译 Rust / Tauri 组件...")
        } else if lower.contains("downloading") || lower.contains("fetching") {
            onStageChange?(.compiling, "正在拉取图标或构建依赖...")
        }
    }

    private func log(_ text: String) {
        let timestamp = Self.timeFormatter.string(from: Date())
        let formattedLine = "[\(timestamp)] \(text)"
        logs.append(formattedLine)
        onLogLine?(formattedLine)
    }

    private func finalizeProcessExecution(config: PakeConfig, exitCode: Int32) -> Result<[PakeOutputItem], Error> {
        let duration = startTime.map { Date().timeIntervalSince($0) } ?? 0
        let formattedDuration = String(format: "%.2f", duration)

        let stdoutString = String(data: stdoutData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if config.verboseDebug {
            log("[DEBUG] [进程已退出] ExitCode: \(exitCode), 耗时: \(formattedDuration)s")
            log("[DEBUG] [stdout 数据字节数] \(stdoutData.count) bytes")
            if !stdoutString.isEmpty {
                log("[DEBUG] [stdout 原始内容] \(stdoutString)")
            } else {
                log("[DEBUG] [stdout 原始内容为空]")
            }
        }

        // 尝试解析 JSON 输出
        if let data = stdoutString.data(using: .utf8),
           let jsonResult = try? JSONDecoder().decode(PakeJsonResult.self, from: data) {

            if jsonResult.ok {
                self.status = .success(outputs: jsonResult.outputs)
                log("[PakeGUI] ✔ 打包成功！总耗时: \(formattedDuration) 秒，产物数量: \(jsonResult.outputs.count)")
                for output in jsonResult.outputs {
                    log("  - [\(output.format)] \(output.fileName) (\(output.formattedSize))")
                    if config.verboseDebug {
                        log("[DEBUG]   产物绝对路径: \(output.path)")
                    }
                }
                return .success(jsonResult.outputs)
            } else {
                let errMessage = jsonResult.error?.message ?? "构建未成功返回"
                let hint = jsonResult.error?.hint
                self.status = .failure(message: errMessage, hint: hint)
                log("[PakeGUI] ✖ 打包失败: \(errMessage)")
                if let hint = hint {
                    log("  提示: \(hint)")
                }
                if config.verboseDebug {
                    log("[DEBUG] [错误详情代码] \(jsonResult.error?.code ?? "未知")")
                }
                return .failure(makeError(code: Int(exitCode), message: errMessage, hint: hint))
            }
        }

        // 若 stdout 未输出标准 JSON，通过退出码判断
        if exitCode == 0 {
            self.status = .success(outputs: [])
            log("[PakeGUI] ✔ 打包已结束 (进程退出码: 0, 耗时: \(formattedDuration)s)")
            return .success([])
        } else {
            let errorDesc: String
            var hint: String? = nil

            switch exitCode {
            case 2:
                errorDesc = "参数错误 (INVALID_INPUT)"
                hint = "请检查填写的网址、名称、注入文件或尺寸是否正确"
            case 3:
                errorDesc = "构建失败 (BUILD_FAILED)"
                hint = "网络超时或编译出错，请查看日志详情"
            case 4:
                errorDesc = "环境依赖缺失 (ENV_MISSING)"
                hint = "请确保已安装 Node 与 Rust 环境"
            default:
                errorDesc = "进程异常退出 (退出码: \(exitCode))"
            }

            self.status = .failure(message: errorDesc, hint: hint)
            log("[PakeGUI] ✖ \(errorDesc) (耗时: \(formattedDuration)s)")
            if let hint = hint {
                log("  提示: \(hint)")
            }
            return .failure(makeError(code: Int(exitCode), message: errorDesc, hint: hint))
        }
    }

    private func makeError(code: Int, message: String, hint: String?) -> NSError {
        var userInfo: [String: Any] = [NSLocalizedDescriptionKey: message]
        if let hint = hint, !hint.isEmpty {
            userInfo[NSLocalizedRecoverySuggestionErrorKey] = hint
        }
        return NSError(domain: "PakeExecutor", code: code, userInfo: userInfo)
    }
}
