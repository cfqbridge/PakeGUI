import SwiftUI
import AppKit
import Combine

public enum DetailTab: String, CaseIterable, Identifiable, Sendable {
    case general = "通用与外观"
    case output = "输出与部署"
    case advanced = "高级与注入"

    public var id: String { rawValue }
}

@MainActor
public final class PakeViewModel: ObservableObject {
    @Published public var envStatus: EnvironmentStatus?
    @Published public var isLogExpanded = false
    @Published public var selectedTaskId: UUID? = nil
    @Published public var selectedDetailTab: DetailTab = .general
    @Published public var isShowingImportSheet: Bool = false
    @Published public var importSheetInput: String = ""
    @Published public var isShowingMaintenanceSheet: Bool = false
    @Published public var selectedUpgradeMethod: PakeCliManager.UpgradeMethod = .homebrew
    @Published public var isolateBrewUpgrade: Bool = false

    public var batchExecutor = PakeBatchExecutor()
    public var cliManager = PakeCliManager()
    private var cancellables = Set<AnyCancellable>()

    public init() {
        // 绑定批量执行器变更
        batchExecutor.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // 绑定 CLI 管理器变更
        cliManager.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // 默认选中第一个任务
        if let first = batchExecutor.tasks.first {
            selectedTaskId = first.id
        }
    }

    public func refreshEnvironment() async {
        let status = await PakeEnvironment.detect(checkOnlineUpdate: true)
        self.envStatus = status

        // 智能根据安装源预设最适配的升级方式
        if status.installSource == .npm {
            self.selectedUpgradeMethod = .npm
        } else {
            self.selectedUpgradeMethod = .homebrew
        }

        // 若任务列表中的应用未配置版本号，自动以当前 Pake 版本作为默认值
        if let ver = status.pakeVersion, !ver.isEmpty {
            for i in 0..<batchExecutor.tasks.count {
                if batchExecutor.tasks[i].config.appVersion.isEmpty {
                    batchExecutor.tasks[i].config.appVersion = ver
                }
            }
        }
    }

    public func executeCliUpgrade() {
        Task {
            let success = await cliManager.executeUpgrade(
                method: selectedUpgradeMethod,
                isolateHomebrew: isolateBrewUpgrade
            )
            if success {
                await refreshEnvironment()
            }
        }
    }

    // MARK: - 任务与构建操作
    public func startCurrentTask() {
        guard let id = selectedTaskId else { return }
        withAnimation {
            self.isLogExpanded = true
        }
        Task {
            await batchExecutor.buildSingleTask(id: id)
        }
    }

    public func startBatchBuild(rebuildAll: Bool = false) {
        withAnimation {
            self.isLogExpanded = true
        }
        Task {
            await batchExecutor.startBatch(forceRebuildAll: rebuildAll)
        }
    }

    public func stopBuild() {
        batchExecutor.stopBatch()
    }

    public func clearLogs() {
        batchExecutor.clearLogs()
    }

    public func addNewTask() {
        let defaultVer = envStatus?.pakeVersion ?? PakeConfig.fallbackPakeVersion
        let newId = batchExecutor.addTask(defaultVersion: defaultVer)
        selectedTaskId = newId
    }

    public func removeCurrentTask() {
        guard let id = selectedTaskId else { return }
        batchExecutor.removeTask(id: id)
        selectedTaskId = batchExecutor.tasks.first?.id
    }

    // MARK: - 导入与导出
    public func exportSuite() {
        batchExecutor.exportTasksToFile()
    }

    public func importFromFile() {
        batchExecutor.importTasksFromFile()
        if let first = batchExecutor.tasks.first {
            selectedTaskId = first.id
        }
    }

    public func importFromText() {
        batchExecutor.importTasks(fromText: importSheetInput)
        if let first = batchExecutor.tasks.first {
            selectedTaskId = first.id
        }
        importSheetInput = ""
    }

    // MARK: - 智能辅助
    public func autoFillAppName(for taskId: UUID, from urlString: String) {
        guard let index = batchExecutor.tasks.firstIndex(where: { $0.id == taskId }) else { return }
        let currentName = batchExecutor.tasks[index].config.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard currentName.isEmpty else { return }

        let cleaned = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        var targetHost: String?
        if let directUrl = URL(string: cleaned), let host = directUrl.host {
            targetHost = host
        } else if let fallbackUrl = URL(string: "https://\(cleaned)"), let host = fallbackUrl.host {
            targetHost = host
        }

        guard let host = targetHost else { return }
        let parts = host.components(separatedBy: ".").filter { $0 != "www" }
        if let mainPart = parts.first, !mainPart.isEmpty {
            batchExecutor.tasks[index].config.name = mainPart.capitalized
        }
    }

    public func selectOutputDirectory(for taskId: UUID) {
        guard let index = batchExecutor.tasks.firstIndex(where: { $0.id == taskId }) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = batchExecutor.tasks[index].config.outputDir
        panel.prompt = "选择"
        if panel.runModal() == .OK, let dir = panel.url {
            batchExecutor.tasks[index].config.outputDir = dir
        }
    }

    public func selectInstallDirectory(for taskId: UUID) {
        guard let index = batchExecutor.tasks.firstIndex(where: { $0.id == taskId }) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        let currentPath = (batchExecutor.tasks[index].config.installDirectory as NSString).expandingTildeInPath
        panel.directoryURL = URL(fileURLWithPath: currentPath)
        panel.prompt = "选择安装归类目录"
        if panel.runModal() == .OK, let dir = panel.url {
            batchExecutor.tasks[index].config.installDirectory = dir.path
        }
    }
}
