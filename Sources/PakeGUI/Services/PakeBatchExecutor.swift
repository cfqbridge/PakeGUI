import Foundation
import AppKit
import Combine

@MainActor
public final class PakeBatchExecutor: ObservableObject {
    @Published public var tasks: [BatchTask] = []
    @Published public private(set) var isBatchRunning: Bool = false
    @Published public private(set) var currentRunningTaskId: UUID? = nil
    @Published public private(set) var currentBuildStage: BuildStage = .preparing
    @Published public private(set) var currentStageDetail: String = ""

    /// 独立节流日志缓冲区（仅由 ConsoleLogView 观察，避免刷屏触发主界面全量重绘）
    public let logBuffer = PakeLogBuffer()

    public var singleExecutor = PakeExecutor()
    private var isCancellationRequested = false
    private let persistence: PakeTaskPersistence?
    private var cancellables = Set<AnyCancellable>()

    public init(persistence: PakeTaskPersistence? = .shared) {
        self.persistence = persistence

        // 绑定单任务执行器的日志与构建阶段回调
        singleExecutor.onLogLine = { [weak self] line in
            self?.appendLog(line)
        }
        singleExecutor.onStageChange = { [weak self] stage, detail in
            self?.currentBuildStage = stage
            self?.currentStageDetail = detail
        }

        // 启动时优先恢复本地持久化队列；若无则初始化一个默认待配置任务
        if let restored = persistence?.loadTasks(), !restored.isEmpty {
            self.tasks = restored
        } else {
            self.tasks = [BatchTask()]
        }

        // 监听任务列表变更：800ms 防抖自动落盘，并在应用退出前立即保存
        if let persistence {
            $tasks
                .dropFirst()
                .debounce(for: .milliseconds(800), scheduler: RunLoop.main)
                .sink { latestTasks in
                    persistence.saveTasks(latestTasks)
                }
                .store(in: &cancellables)

            NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
                .sink { [weak self] _ in
                    guard let self else { return }
                    persistence.saveTasks(self.tasks)
                }
                .store(in: &cancellables)
        }
    }

    /// 立即将当前任务队列落盘（适用于测试或关键节点强制保存）
    @discardableResult
    public func saveTasksNow() -> Bool {
        persistence?.saveTasks(tasks) ?? false
    }

    public var completedSuccessCount: Int {
        tasks.filter {
            if case .success = $0.status { return true }
            return false
        }.count
    }

    public var completedFailureCount: Int {
        tasks.filter {
            if case .failure = $0.status { return true }
            return false
        }.count
    }

    public var progressRatio: Double {
        guard !tasks.isEmpty else { return 0 }
        let finished = completedSuccessCount + completedFailureCount
        return Double(finished) / Double(tasks.count)
    }

    public func addTask(url: String = "", name: String = "", defaultVersion: String = "") -> UUID {
        var cfg = PakeConfig()
        cfg.url = url
        cfg.name = name
        cfg.appVersion = defaultVersion
        let task = BatchTask(config: cfg)
        tasks.append(task)
        return task.id
    }

    public func removeTask(id: UUID) {
        guard !isBatchRunning else { return }
        tasks.removeAll { $0.id == id }
        if tasks.isEmpty {
            tasks.append(BatchTask())
        }
    }

    public func duplicateTask(id: UUID) -> UUID? {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return nil }
        var copy = tasks[index]
        copy.id = UUID()
        copy.status = .idle
        copy.createdAt = Date()
        tasks.insert(copy, at: index + 1)
        return copy.id
    }

    public func clearTasks() {
        guard !isBatchRunning else { return }
        tasks.removeAll()
        tasks.append(BatchTask())
    }

    public func clearLogs() {
        logBuffer.clear()
        singleExecutor.clearLogs()
    }

    // MARK: - 单项打包
    public func buildSingleTask(id: UUID) async {
        guard !isBatchRunning else { return }
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }

        isBatchRunning = true
        isCancellationRequested = false
        currentRunningTaskId = id
        let taskTitle = tasks[index].displayTitle
        PakeLogStore.shared.appendSessionHeader(title: "单项打包: \(taskTitle)", channel: .build)
        appendLog("\n[PakeGUI] 🚀 开始打包单项应用: \(taskTitle)")

        await runAndFinalizeTask(id: id, taskTitle: taskTitle, logPrefix: "[PakeGUI]")

        currentRunningTaskId = nil
        isBatchRunning = false
    }

    // MARK: - 批量全部打包 / 一键重构
    public func startBatch(forceRebuildAll: Bool = false) async {
        guard !isBatchRunning, !tasks.isEmpty else { return }

        isBatchRunning = true
        isCancellationRequested = false

        PakeLogStore.shared.appendSessionHeader(
            title: "批量打包 (\(forceRebuildAll ? "全部重构" : "未完成项"), 共 \(tasks.count) 项)",
            channel: .build
        )
        appendLog("\n[PakeQueue] ========================================")
        appendLog("[PakeQueue] 🚀 批量任务启动 (强制全部重构: \(forceRebuildAll)), 总任务数: \(tasks.count)")

        var targetIds: [UUID] = []
        for i in 0..<tasks.count {
            if forceRebuildAll {
                tasks[i].status = .queued
                targetIds.append(tasks[i].id)
            } else if case .success = tasks[i].status {
                // 保留成功状态
            } else {
                tasks[i].status = .queued
                targetIds.append(tasks[i].id)
            }
        }

        for (stepIdx, taskId) in targetIds.enumerated() {
            if isCancellationRequested {
                appendLog("[PakeQueue] ⏹ 批量任务已被用户取消。")
                break
            }

            guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else {
                continue
            }

            if !forceRebuildAll, case .success = tasks[idx].status {
                continue
            }

            currentRunningTaskId = taskId
            let taskTitle = tasks[idx].displayTitle

            appendLog("\n[PakeQueue] ----------------------------------------")
            appendLog("[PakeQueue] [\(stepIdx + 1)/\(targetIds.count)] 正在处理任务: \(taskTitle)")

            await runAndFinalizeTask(id: taskId, taskTitle: taskTitle, logPrefix: "[PakeQueue]")
        }

        currentRunningTaskId = nil
        isBatchRunning = false

        appendLog("\n[PakeQueue] ========================================")
        appendLog("[PakeQueue] 🏁 任务处理完成！成功: \(completedSuccessCount) 个，失败: \(completedFailureCount) 个")
        logBuffer.flushNow()
    }

    private func runAndFinalizeTask(id: UUID, taskTitle: String, logPrefix: String) async {
        guard let startIndex = tasks.firstIndex(where: { $0.id == id }) else { return }
        let startTime = Date()
        let config = tasks[startIndex].config

        currentBuildStage = .preparing
        currentStageDetail = "正在检测工具链与生成参数..."
        tasks[startIndex].installedAppPath = nil
        tasks[startIndex].zipArchivePath = nil
        tasks[startIndex].warnings = []
        tasks[startIndex].status = .running(startedAt: startTime)

        // 若 Pake 基础构建产物是中间 .app，则在临时暂存目录编译，避免在用户分发目录留下多余 .app
        let stagingDir: URL? = config.usesStagingWorkingDirectory
            ? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PakeGUI_Staging_\(UUID().uuidString)")
            : nil
        defer {
            if let stagingDir, FileManager.default.fileExists(atPath: stagingDir.path) {
                try? FileManager.default.removeItem(at: stagingDir)
            }
        }

        let result = await singleExecutor.run(config: config, workingDirectory: stagingDir)
        let duration = Date().timeIntervalSince(startTime)

        guard let currentIndex = tasks.firstIndex(where: { $0.id == id }) else { return }
        switch result {
        case .success(let outputs):
            if isCancellationRequested {
                tasks[currentIndex].status = .idle
                appendLog("\(logPrefix) ⏹ 任务 [\(taskTitle)] 已由用户中止。")
                return
            }
            if config.needsPostProcessing {
                currentBuildStage = .postProcessing
                currentStageDetail = config.needsCustomDmg ? "正在渲染定制 DMG 与执行部署..." : "正在部署应用与打包归档..."
            }
            let post = await PakePostProcessor.process(
                config: config,
                outputs: outputs,
                stagingDir: stagingDir,
                log: { [weak self] line in self?.appendLog(line) }
            )
            tasks[currentIndex].installedAppPath = post.installedAppPath
            tasks[currentIndex].zipArchivePath = post.zipArchivePath

            // 若用户勾选了 .app 但部署失败：无其他产物时直接标失败；有其他产物时记录告警并在横幅提示
            if let installError = post.installError {
                if post.finalOutputs.isEmpty {
                    tasks[currentIndex].status = .failure(
                        message: installError,
                        hint: "请检查目录写入权限，或在「输出与部署」页将应用部署目录改为免提权的 ~/Applications/Pake 后重试。"
                    )
                    appendLog("\(logPrefix) ✖ 任务 [\(taskTitle)] 应用部署失败: \(installError)")
                    logBuffer.flushNow()
                    return
                } else {
                    tasks[currentIndex].warnings.append("\(installError)（其他分发包已正常生成；如需部署 .app，建议改用免提权的 ~/Applications/Pake）")
                }
            }

            currentBuildStage = .completed
            currentStageDetail = "构建与部署全部完成"
            tasks[currentIndex].status = .success(outputs: post.finalOutputs, duration: duration)
            appendLog("\(logPrefix) ✔ 任务 [\(taskTitle)] 全部就绪 (耗时: \(String(format: "%.1f", duration))s)")
            logBuffer.flushNow()
        case .failure(let error):
            if isCancellationRequested {
                tasks[currentIndex].status = .idle
                appendLog("\(logPrefix) ⏹ 任务 [\(taskTitle)] 已由用户中止。")
            } else {
                let hint = (error as NSError).userInfo[NSLocalizedRecoverySuggestionErrorKey] as? String
                tasks[currentIndex].status = .failure(message: error.localizedDescription, hint: hint)
                appendLog("\(logPrefix) ✖ 任务 [\(taskTitle)] 打包失败: \(error.localizedDescription)")
            }
        }
    }

    public func stopBatch() {
        guard isBatchRunning else { return }
        isCancellationRequested = true
        currentStageDetail = "正在中止当前任务..."
        appendLog("[PakeQueue] ⚠️ 收到中止指令，正在停止当前构建进程...")
        singleExecutor.terminate()

        for i in 0..<tasks.count {
            if case .queued = tasks[i].status {
                tasks[i].status = .idle
            }
        }
    }

    // MARK: - 任务清单备份与导出 / 导入
    public func exportTasksToFile() {
        let validConfigs = tasks.map { $0.config }.filter { !$0.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let suite = PakeTaskSuite(apps: validConfigs.isEmpty ? tasks.map { $0.config } : validConfigs)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(suite) else { return }

        let panel = NSSavePanel()
        panel.title = "导出 PakeGUI 任务配置清单"
        panel.nameFieldStringValue = "pake-apps-suite.json"
        panel.allowedContentTypes = [.json]
        panel.prompt = "导出"

        if panel.runModal() == .OK, let targetUrl = panel.url {
            do {
                try data.write(to: targetUrl, options: .atomic)
                appendLog("[PakeSuite] 💾 成功导出 \(suite.apps.count) 个应用配置至: \(targetUrl.path)")
            } catch {
                appendLog("[PakeSuite] ❌ 导出配置文件失败: \(error.localizedDescription)")
            }
            logBuffer.flushNow()
        }
    }

    public func importTasksFromFile() {
        let panel = NSOpenPanel()
        panel.title = "选择 PakeGUI 任务配置文件 (.json)"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.prompt = "导入"

        if panel.runModal() == .OK, let url = panel.url,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            importTasks(fromText: text)
        }
    }

    /// 智能识别 JSON 备份或纯文本 URL 清单导入
    public func importTasks(fromText text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // 尝试以 JSON 解码（若以 { 或 [ 开头则视为 JSON，解析失败时直接报错而不降级生成垃圾 URL）
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            let decoder = JSONDecoder()
            if let data = trimmed.data(using: .utf8) {
                if let suite = try? decoder.decode(PakeTaskSuite.self, from: data) {
                    importConfigs(suite.apps)
                    appendLog("[PakeSuite] 📥 成功从套件配置导入 \(suite.apps.count) 个应用！")
                    logBuffer.flushNow()
                    return
                } else if let configs = try? decoder.decode([PakeConfig].self, from: data) {
                    importConfigs(configs)
                    appendLog("[PakeSuite] 📥 成功从配置数组导入 \(configs.count) 个应用！")
                    logBuffer.flushNow()
                    return
                } else if let importedTasks = try? decoder.decode([BatchTask].self, from: data) {
                    importConfigs(importedTasks.map { $0.config })
                    appendLog("[PakeSuite] 📥 成功从任务列表导入 \(importedTasks.count) 个应用！")
                    logBuffer.flushNow()
                    return
                } else {
                    let detail: String
                    do {
                        _ = try decoder.decode(PakeTaskSuite.self, from: data)
                        detail = "未知 JSON 结构"
                    } catch {
                        detail = error.localizedDescription
                    }
                    appendLog("[PakeSuite] ❌ JSON 备份解析失败，已中止导入（未降级为 URL 列表）: \(detail)")
                    logBuffer.flushNow()
                    return
                }
            }
            return
        }

        // 逐行 URL 文本解析（校验合法 host，过滤无效行）
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var newConfigs: [PakeConfig] = []
        var skippedCount = 0
        for line in lines {
            let candidateUrl = line.contains("://") ? line : "https://\(line)"
            guard let parsed = URL(string: candidateUrl),
                  let host = parsed.host,
                  !host.isEmpty,
                  host.contains(".") || host == "localhost" else {
                skippedCount += 1
                continue
            }
            var config = PakeConfig()
            config.url = candidateUrl

            let parts = host.components(separatedBy: ".").filter { $0 != "www" }
            if let first = parts.first, !first.isEmpty {
                config.name = first.capitalized
            }
            newConfigs.append(config)
        }

        if !newConfigs.isEmpty {
            importConfigs(newConfigs)
            let skipNote = skippedCount > 0 ? "（已忽略 \(skippedCount) 行无效内容）" : ""
            appendLog("[PakeSuite] 📥 成功从 URL 列表导入 \(newConfigs.count) 个网页\(skipNote)！")
            logBuffer.flushNow()
        } else if skippedCount > 0 {
            appendLog("[PakeSuite] ⚠️ 未识别到有效网址（已忽略 \(skippedCount) 行无效内容）。")
            logBuffer.flushNow()
        }
    }

    private func importConfigs(_ configs: [PakeConfig]) {
        // 如果当前只有 1 个空白任务且未在构建中，则直接替换
        if !isBatchRunning, tasks.count == 1, tasks[0].config.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tasks.removeAll()
        }

        for cfg in configs {
            tasks.append(BatchTask(config: cfg))
        }
    }

    private func appendLog(_ msg: String) {
        logBuffer.append(msg)
        PakeLogStore.shared.append(msg, channel: .build)
    }
}
