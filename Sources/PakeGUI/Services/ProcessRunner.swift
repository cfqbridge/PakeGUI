import Foundation
import Darwin

/// 统一子进程执行结果
public struct ProcessRunResult: Sendable {
    public let exitCode: Int32
    public let stdout: Data
    public let stderr: Data
    public let timedOut: Bool
    public let launchError: String?

    public var stdoutString: String {
        String(data: stdout, encoding: .utf8) ?? ""
    }

    public var stderrString: String {
        String(data: stderr, encoding: .utf8) ?? ""
    }
}

/// 统一、Swift 6 并发安全的子进程执行与进程树管理工具
/// - 边执行边读 stdout/stderr，避免 64KB pipe 写满死锁
/// - 使用 terminationHandler 替代阻塞线程的 waitUntilExit
/// - 支持超时控制与整棵进程树（含 cargo/rustc/tauri 子进程）终止
public enum ProcessRunner {
    /// 递归收集指定进程的全部子孙 PID（自底向上排列，便于先停子进程再停父进程）
    public static func descendantPids(of rootPid: Int32) -> [Int32] {
        guard rootPid > 0 else { return [] }
        var visited = Set<Int32>()
        var ordered: [Int32] = []

        func collect(_ pid: Int32) {
            guard !visited.contains(pid) else { return }
            visited.insert(pid)
            let children = directChildPids(of: pid)
            for child in children {
                collect(child)
            }
            if pid != rootPid {
                ordered.append(pid)
            }
        }

        collect(rootPid)
        return ordered
    }

    private static func directChildPids(of parentPid: Int32) -> [Int32] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-P", String(parentPid)]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            guard let text = String(data: data, encoding: .utf8) else { return [] }
            return text.split(whereSeparator: \.isNewline).compactMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
        } catch {
            return []
        }
    }

    /// 优雅终止整棵进程树：先发送 SIGTERM，超时仍存活则补发 SIGKILL
    public static func terminateProcessTree(pid: Int32, gracePeriodSeconds: TimeInterval = 1.5) {
        guard pid > 0 else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let targets = descendantPids(of: pid) + [pid]
            for target in targets {
                _ = Darwin.kill(target, SIGTERM)
            }

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + gracePeriodSeconds) {
                let remaining = Set(targets + descendantPids(of: pid))
                for target in remaining {
                    if Darwin.kill(target, 0) == 0 {
                        _ = Darwin.kill(target, SIGKILL)
                    }
                }
            }
        }
    }

    /// 一次性运行命令并收集完整输出（支持超时，防止 pipe 死锁）
    public static func run(
        executable: String,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        workingDirectory: URL? = nil,
        timeout: TimeInterval? = nil
    ) async -> ProcessRunResult {
        let streaming = StreamingProcess(
            executable: executable,
            arguments: arguments,
            environment: environment,
            workingDirectory: workingDirectory,
            timeout: timeout
        )
        return await streaming.runAndWait()
    }
}

/// 支持严格保序流式回调与整棵进程树中止的可控子进程封装
public final class StreamingProcess: @unchecked Sendable {
    private let executable: String
    private let arguments: [String]
    private let environment: [String: String]?
    private let workingDirectory: URL?
    private let timeout: TimeInterval?
    private let onStdoutLine: (@Sendable (String) -> Void)?
    private let onStderrLine: (@Sendable (String) -> Void)?

    private let ioQueue = DispatchQueue(label: "fun.tw93.pakegui.streaming-process")
    private var process: Process?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var continuation: CheckedContinuation<ProcessRunResult, Never>?
    private var timeoutWorkItem: DispatchWorkItem?
    private var hasFinished = false
    private var stdoutData = Data()
    private var stderrData = Data()
    private var stdoutResidual = ""
    private var stderrResidual = ""
    private var isTerminatedByUser = false
    private var didTimeOut = false
    private var currentPid: Int32 = 0

    public init(
        executable: String,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        workingDirectory: URL? = nil,
        timeout: TimeInterval? = nil,
        onStdoutLine: (@Sendable (String) -> Void)? = nil,
        onStderrLine: (@Sendable (String) -> Void)? = nil
    ) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.workingDirectory = workingDirectory
        self.timeout = timeout
        self.onStdoutLine = onStdoutLine
        self.onStderrLine = onStderrLine
    }

    public var pid: Int32 {
        ioQueue.sync { currentPid }
    }

    /// 主动终止整棵进程树（不阻塞调用线程）
    public func terminateTree() {
        let targetPid: Int32 = ioQueue.sync {
            isTerminatedByUser = true
            return currentPid
        }
        if targetPid > 0 {
            ProcessRunner.terminateProcessTree(pid: targetPid)
        }
    }

    public func runAndWait() async -> ProcessRunResult {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            if let environment {
                process.environment = environment
            }
            if let workingDirectory {
                process.currentDirectoryURL = workingDirectory
            }

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            self.ioQueue.sync {
                self.process = process
                self.stdoutPipe = outPipe
                self.stderrPipe = errPipe
                self.continuation = continuation
                self.hasFinished = false
            }

            outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard let self else { return }
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    return
                }
                self.ioQueue.async {
                    self.appendStdoutLocked(data)
                }
            }

            errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard let self else { return }
                if data.isEmpty {
                    handle.readabilityHandler = nil
                    return
                }
                self.ioQueue.async {
                    self.appendStderrLocked(data)
                }
            }

            process.terminationHandler = { [weak self] proc in
                self?.finishOnce(exitCode: proc.terminationStatus, launchError: nil)
            }

            do {
                try process.run()
                let pid = process.processIdentifier
                self.ioQueue.sync {
                    self.currentPid = pid
                }

                // 关闭父进程侧的写端，防止 EOF 信号延迟
                try? outPipe.fileHandleForWriting.close()
                try? errPipe.fileHandleForWriting.close()

                if let timeout, timeout > 0 {
                    let workItem = DispatchWorkItem { [weak self] in
                        self?.handleTimeoutLocked(pid: pid)
                    }
                    self.ioQueue.sync {
                        self.timeoutWorkItem = workItem
                    }
                    self.ioQueue.asyncAfter(deadline: .now() + timeout, execute: workItem)
                }
            } catch {
                self.finishOnce(exitCode: -1, launchError: error.localizedDescription)
            }
        }
    }

    private func handleTimeoutLocked(pid: Int32) {
        guard !hasFinished else { return }
        didTimeOut = true
        ProcessRunner.terminateProcessTree(pid: pid, gracePeriodSeconds: 0.5)
        // 若进程树在 0.8s 内仍未触发 terminationHandler，兜底返回超时结果
        ioQueue.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.finishOnce(exitCode: -1, launchError: nil)
        }
    }

    private func finishOnce(exitCode: Int32, launchError: String?) {
        ioQueue.async { [weak self] in
            guard let self, !self.hasFinished else { return }
            self.hasFinished = true
            self.timeoutWorkItem?.cancel()
            self.timeoutWorkItem = nil

            let outPipe = self.stdoutPipe
            let errPipe = self.stderrPipe
            outPipe?.fileHandleForReading.readabilityHandler = nil
            errPipe?.fileHandleForReading.readabilityHandler = nil

            // 仅在正常退出且非超时/非主动中止时读取可能残留的最后缓冲区，防止孤儿进程占住写端导致阻塞
            if launchError == nil && !self.isTerminatedByUser && !self.didTimeOut {
                if let tailOut = outPipe?.fileHandleForReading.availableData, !tailOut.isEmpty {
                    self.appendStdoutLocked(tailOut)
                }
                if let tailErr = errPipe?.fileHandleForReading.availableData, !tailErr.isEmpty {
                    self.appendStderrLocked(tailErr)
                }
            }

            self.flushResidualsLocked()
            try? outPipe?.fileHandleForReading.close()
            try? errPipe?.fileHandleForReading.close()

            let result = ProcessRunResult(
                exitCode: exitCode,
                stdout: self.stdoutData,
                stderr: self.stderrData,
                timedOut: self.didTimeOut,
                launchError: launchError
            )
            let cont = self.continuation
            self.continuation = nil
            self.stdoutPipe = nil
            self.stderrPipe = nil
            self.process = nil
            cont?.resume(returning: result)
        }
    }

    // MARK: - 串行队列内严格保序累积与按行切分

    private func appendStdoutLocked(_ data: Data) {
        stdoutData.append(data)
        guard let onStdoutLine, let text = String(data: data, encoding: .utf8) else { return }
        emitLines(text: text, residual: &stdoutResidual, handler: onStdoutLine)
    }

    private func appendStderrLocked(_ data: Data) {
        stderrData.append(data)
        guard let onStderrLine, let text = String(data: data, encoding: .utf8) else { return }
        emitLines(text: text, residual: &stderrResidual, handler: onStderrLine)
    }

    private func emitLines(text: String, residual: inout String, handler: (String) -> Void) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let combined = residual + normalized
        let parts = combined.components(separatedBy: "\n")
        if combined.hasSuffix("\n") {
            residual = ""
            for line in parts where !line.isEmpty {
                handler(line)
            }
        } else {
            residual = parts.last ?? ""
            for line in parts.dropLast() where !line.isEmpty {
                handler(line)
            }
        }
    }

    private func flushResidualsLocked() {
        if !stdoutResidual.isEmpty {
            onStdoutLine?(stdoutResidual)
            stdoutResidual = ""
        }
        if !stderrResidual.isEmpty {
            onStderrLine?(stderrResidual)
            stderrResidual = ""
        }
    }
}
