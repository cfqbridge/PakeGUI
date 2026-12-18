import SwiftUI
import AppKit

struct ContentView: View {
    @StateObject private var vm = PakeViewModel()

    var body: some View {
        VStack(spacing: 0) {
            // 顶部精简导航与核心操作栏
            topToolbar
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // 核心主区：左侧任务列表 + 右侧分标签页配置面板
            HSplitView {
                // 左侧任务侧边栏
                taskSidebar
                    .frame(minWidth: 210, idealWidth: 230, maxWidth: 280)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.4))

                // 右侧详情面板
                Group {
                    if let selectedId = vm.selectedTaskId,
                       let index = vm.batchExecutor.tasks.firstIndex(where: { $0.id == selectedId }) {
                        taskDetailView(index: index)
                    } else {
                        emptySelectionView
                    }
                }
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.windowBackgroundColor))
            }

            Divider()

            // 底部折叠终端日志控制台
            ConsoleLogView(
                logBuffer: vm.batchExecutor.logBuffer,
                onClear: { vm.clearLogs() },
                isExpanded: $vm.isLogExpanded
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(minWidth: 820, minHeight: 640)
        .task {
            await vm.refreshEnvironment()
        }
        .sheet(isPresented: $vm.isShowingImportSheet) {
            BatchImportSheetView(
                isPresented: $vm.isShowingImportSheet,
                inputText: $vm.importSheetInput
            ) {
                vm.importFromText()
            }
        }
        .sheet(isPresented: $vm.isShowingMaintenanceSheet) {
            PakeCliMaintenanceView(
                vm: vm,
                isPresented: $vm.isShowingMaintenanceSheet
            )
        }
    }

    // MARK: - 顶部工具栏（精简去重）
    private var topToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "shippingbox.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("PakeGUI")
                            .font(.headline.bold())
                        Text("v\(PakeTaskSuite.currentAppVersion)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.12))
                            .foregroundStyle(.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    Text("网页原生应用工作台")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 10) {
                // 套件导入/导出收归统一菜单
                Menu {
                    Button("从备份文件导入 (.json)...") {
                        vm.importFromFile()
                    }
                    Button("粘贴网址清单 / JSON 备份...") {
                        vm.importSheetInput = ""
                        vm.isShowingImportSheet = true
                    }
                    Divider()
                    Button("导出套件备份 (.json)...") {
                        vm.exportSuite()
                    }
                } label: {
                    Label("套件备份", systemImage: "square.stack.3d.up")
                }
                .menuStyle(.borderedButton)
                .help("导入或导出任务队列配置备份")

                if vm.batchExecutor.isBatchRunning {
                    Button(role: .destructive) {
                        vm.stopBuild()
                    } label: {
                        Label("中止执行", systemImage: "xmark.circle")
                    }
                } else {
                    Menu {
                        Button {
                            vm.startBatchBuild(rebuildAll: false)
                        } label: {
                            Label("打包未完成的任务", systemImage: "play.fill")
                        }

                        Button {
                            vm.startBatchBuild(rebuildAll: true)
                        } label: {
                            Label("一键重构全部应用", systemImage: "arrow.triangle.2.circlepath")
                        }
                    } label: {
                        Label("全部打包 (\(vm.batchExecutor.tasks.count))", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.batchExecutor.tasks.isEmpty)
                }

                Divider()
                    .frame(height: 18)

                EnvironmentBadgeView(status: vm.envStatus) {
                    vm.isShowingMaintenanceSheet = true
                }
            }
        }
    }

    // MARK: - 左侧任务侧边栏
    private var taskSidebar: some View {
        VStack(spacing: 0) {
            // 列表头部：统计 + 新建按钮
            HStack {
                Text("应用清单 (\(vm.batchExecutor.tasks.count))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    vm.addNewTask()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("新建应用")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Divider()

            // 任务原生侧边栏列表
            List(selection: $vm.selectedTaskId) {
                ForEach(vm.batchExecutor.tasks) { task in
                    taskSidebarRow(task)
                        .tag(task.id)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)

            Divider()

            // 列表底栏：完成进度 + 清空
            HStack {
                if vm.batchExecutor.completedSuccessCount > 0 {
                    Text("已完成 \(vm.batchExecutor.completedSuccessCount)/\(vm.batchExecutor.tasks.count)")
                        .font(.caption2)
                        .foregroundStyle(.green)
                } else {
                    Text("共 \(vm.batchExecutor.tasks.count) 项")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                if vm.batchExecutor.tasks.count > 1 {
                    Button("清空列表") {
                        vm.batchExecutor.clearTasks()
                        vm.selectedTaskId = vm.batchExecutor.tasks.first?.id
                    }
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundStyle(.red.opacity(0.8))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(NSColor.controlBackgroundColor))
        }
    }

    @ViewBuilder
    private func taskSidebarRow(_ task: BatchTask) -> some View {
        let isRunningCurrent = vm.batchExecutor.currentRunningTaskId == task.id

        HStack(spacing: 10) {
            TaskAppIconView(
                iconPath: task.config.iconPath,
                title: task.displayTitle,
                size: 28
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(task.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    Spacer()

                    Text(task.config.outputSummaryText)
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 5) {
                    Text(task.displaySubtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer()

                    taskStatusIcon(task.status, isRunning: isRunningCurrent)
                        .frame(width: 14)
                }
            }
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button("单独打包此应用") {
                Task {
                    await vm.batchExecutor.buildSingleTask(id: task.id)
                }
            }

            Button("复制副本") {
                if let newId = vm.batchExecutor.duplicateTask(id: task.id) {
                    vm.selectedTaskId = newId
                }
            }

            Divider()

            Button("删除此项", role: .destructive) {
                vm.batchExecutor.removeTask(id: task.id)
                if vm.selectedTaskId == task.id {
                    vm.selectedTaskId = vm.batchExecutor.tasks.first?.id
                }
            }
        }
    }

    @ViewBuilder
    private func taskStatusIcon(_ status: BatchTaskStatus, isRunning: Bool) -> some View {
        if isRunning {
            ProgressView()
                .controlSize(.mini)
        } else {
            switch status {
            case .idle:
                Circle()
                    .fill(Color.gray.opacity(0.4))
                    .frame(width: 7, height: 7)
            case .queued:
                Image(systemName: "clock")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            case .running:
                ProgressView()
                    .controlSize(.mini)
            case .success:
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            case .failure:
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - 右侧详情配置面板（固定头部 + Segmented Tabs + 原生 Grouped Form）
    @ViewBuilder
    private func taskDetailView(index: Int) -> some View {
        let task = vm.batchExecutor.tasks[index]
        let isCurrentRunning = vm.batchExecutor.currentRunningTaskId == task.id

        VStack(spacing: 0) {
            // 固定头部：应用标题 + 状态 + 操作按钮 + 标签页切换器
            VStack(spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(task.displayTitle)
                                .font(.title2.bold())
                            Text("v\(task.config.effectiveAppVersion(fallback: vm.envStatus?.pakeVersion))")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .foregroundStyle(.secondary)
                            Text(task.status.statusBadgeText)
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(statusBadgeColor(task.status).opacity(0.15))
                                .foregroundStyle(statusBadgeColor(task.status))
                                .clipShape(Capsule())
                        }
                        Text(task.config.url.isEmpty ? "请配置目标网页 URL 以开始打包" : task.config.url)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if isCurrentRunning {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在编译...")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button(role: .destructive) {
                                vm.stopBuild()
                            } label: {
                                Text("中止")
                            }
                        }
                    } else {
                        HStack(spacing: 8) {
                            if case .success(let outputs, _) = task.status, let first = outputs.first {
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: first.path)])
                                } label: {
                                    Label("在访达中显示", systemImage: "folder")
                                }
                            }

                            Button {
                                Task {
                                    await vm.batchExecutor.buildSingleTask(id: task.id)
                                }
                            } label: {
                                Label(task.status == .idle ? "立即打包此应用" : "重新打包此应用", systemImage: "hammer.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(task.config.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.batchExecutor.isBatchRunning)
                        }
                    }
                }

                // Segmented 标签页切换条
                Picker("", selection: $vm.selectedDetailTab) {
                    ForEach(DetailTab.allCases) { tab in
                        if tab == .advanced && task.config.hasCustomAdvancedSettings {
                            Text("\(tab.rawValue) •").tag(tab)
                        } else {
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 420)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            // 构建流水线阶段进度条（执行中实时展示当前所处步骤）
            if isCurrentRunning {
                BuildPipelineStepperView(
                    currentStage: vm.batchExecutor.currentBuildStage,
                    stageDetail: vm.batchExecutor.currentStageDetail,
                    needsPostProcessing: task.config.needsPostProcessing
                )
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                Divider()
            }

            // 构建结果横幅（成功或失败时在任意标签页均立即可见）
            if task.status.isTerminal {
                ResultBannerView(task: task) {
                    withAnimation {
                        vm.isLogExpanded = true
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                Divider()
            }

            // 标签页主体（原生 macOS Grouped Form）
            switch vm.selectedDetailTab {
            case .general:
                generalTabForm(index: index, taskId: task.id)
            case .output:
                outputTabForm(index: index, taskId: task.id)
            case .advanced:
                AdvancedOptionsView(config: $vm.batchExecutor.tasks[index].config)
            }
        }
    }

    // MARK: - Tab 1: 通用与外观
    @ViewBuilder
    private func generalTabForm(index: Int, taskId: UUID) -> some View {
        Form {
            Section("应用核心信息") {
                LabeledContent("网页地址 (URL)") {
                    HStack(spacing: 6) {
                        TextField("", text: $vm.batchExecutor.tasks[index].config.url, prompt: Text("https://example.com"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: vm.batchExecutor.tasks[index].config.url) { _, newValue in
                                vm.autoFillAppName(for: taskId, from: newValue)
                            }

                        if !vm.batchExecutor.tasks[index].config.url.isEmpty {
                            Button {
                                vm.batchExecutor.tasks[index].config.url = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LabeledContent("应用名称") {
                    TextField("", text: $vm.batchExecutor.tasks[index].config.name, prompt: Text("例如 GitHub"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                }

                LabeledContent("应用版本号") {
                    HStack(spacing: 10) {
                        TextField("", text: $vm.batchExecutor.tasks[index].config.appVersion, prompt: Text(vm.envStatus?.pakeVersion ?? PakeConfig.fallbackPakeVersion))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 140)

                        if let pakeVer = vm.envStatus?.pakeVersion, !pakeVer.isEmpty,
                           vm.batchExecutor.tasks[index].config.appVersion != pakeVer {
                            Button("设为 Pake 版本 (\(pakeVer))") {
                                vm.batchExecutor.tasks[index].config.appVersion = pakeVer
                            }
                            .font(.caption)
                            .buttonStyle(.link)
                        }

                        Spacer()
                    }
                }

                LabeledContent("应用图标") {
                    IconPickerView(iconPath: $vm.batchExecutor.tasks[index].config.iconPath)
                }
            }

            Section("窗口与外观") {
                LabeledContent("默认窗口尺寸") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            HStack(spacing: 5) {
                                Text("宽")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField("", value: $vm.batchExecutor.tasks[index].config.width, format: .number.grouping(.never), prompt: Text("1200"))
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 72)
                            }

                            HStack(spacing: 5) {
                                Text("高")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField("", value: $vm.batchExecutor.tasks[index].config.height, format: .number.grouping(.never), prompt: Text("780"))
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 72)
                                Text("px")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()
                        }

                        HStack(spacing: 6) {
                            windowSizePresetButton(index: index, label: "标准桌面 1200×780", width: 1200, height: 780)
                            windowSizePresetButton(index: index, label: "紧凑工具 960×680", width: 960, height: 680)
                            windowSizePresetButton(index: index, label: "窄边栏 460×820", width: 460, height: 820)
                        }
                    }
                }

                HStack(alignment: .center, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Toggle("隐藏标题栏（沉浸式外观）", isOn: $vm.batchExecutor.tasks[index].config.hideTitleBar)
                            InfoPopoverButton(
                                title: "隐藏标题栏兼容性提示",
                                message: "部分网站顶部导航栏在隐藏原生标题栏后可能与红黄绿窗口按钮重叠或出现拖拽兼容问题，因此默认关闭，建议确认站点适配后再按需开启。"
                            )
                        }

                        Toggle("深色模式", isOn: $vm.batchExecutor.tasks[index].config.darkMode)
                        Toggle("详细调试日志 (Verbose 输出)", isOn: $vm.batchExecutor.tasks[index].config.verboseDebug)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    WindowPreviewCard(
                        title: vm.batchExecutor.tasks[index].displayTitle,
                        width: vm.batchExecutor.tasks[index].config.width ?? 1200,
                        height: vm.batchExecutor.tasks[index].config.height ?? 780,
                        hideTitleBar: vm.batchExecutor.tasks[index].config.hideTitleBar,
                        darkMode: vm.batchExecutor.tasks[index].config.darkMode,
                        navigationButtons: vm.batchExecutor.tasks[index].config.navigationButtons
                    )
                }
                .padding(.vertical, 4)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Tab 2: 输出与部署
    @ViewBuilder
    private func outputTabForm(index: Int, taskId: UUID) -> some View {
        let cfg = vm.batchExecutor.tasks[index].config
        let selectedCount = (cfg.outputApp ? 1 : 0) + (cfg.outputDmg ? 1 : 0) + (cfg.outputZip ? 1 : 0)
        let packageDirLabel: String = {
            switch (cfg.outputDmg, cfg.outputZip) {
            case (true, true): return "DMG / ZIP 输出目录"
            case (true, false): return "DMG 输出目录"
            case (false, true): return "ZIP 输出目录"
            case (false, false): return "分发包输出目录"
            }
        }()

        Form {
            Section {
                LabeledContent {
                    InfoPopoverButton(
                        title: "独立应用 (.app)",
                        message: "构建完成后直接部署至下方指定的「应用部署目录」，自动通过 Bundle ID 校验并安全替换同源旧版，同时刷新 Launchpad 启动台与 Spotlight 索引。不会在其他目录残留多余副本。"
                    )
                } label: {
                    Toggle(isOn: $vm.batchExecutor.tasks[index].config.outputApp) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("独立应用 (.app)")
                            Text("本机直接使用，部署后自动加入启动台与 Spotlight")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(cfg.outputApp && selectedCount == 1)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "安装镜像 (.dmg)",
                        message: "生成标准 macOS 磁盘映像安装包，适合跨设备分发或分享给他人；勾选后可在下方自定义安装窗口背景与卷标。"
                    )
                } label: {
                    Toggle(isOn: $vm.batchExecutor.tasks[index].config.outputDmg) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("安装镜像 (.dmg)")
                            Text("标准 macOS 拖拽安装包，适合分享与自定义视觉背景")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(cfg.outputDmg && selectedCount == 1)
                }

                LabeledContent {
                    InfoPopoverButton(
                        title: "绿色压缩包 (.zip)",
                        message: "使用 macOS 原生 ditto 工具打包，完整保留应用代码签名与符号链接，适合直接上传 GitHub Releases 或团队传输。"
                    )
                } label: {
                    Toggle(isOn: $vm.batchExecutor.tasks[index].config.outputZip) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("绿色压缩包 (.zip)")
                            Text("保留完整代码签名，适合上传 Release 或绿色分发")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(cfg.outputZip && selectedCount == 1)
                }
            } header: {
                Text("选择输出产物（可多选，一次编译同时生成）")
            }

            Section("产物存放位置") {
                if cfg.outputApp {
                    LabeledContent("应用 (.app) 预设") {
                        HStack(spacing: 8) {
                            presetDirButton(index: index, label: "/Applications/Pake (推荐)", path: "/Applications/Pake")
                            presetDirButton(index: index, label: "~/Applications/Pake (免提权)", path: "~/Applications/Pake")
                            presetDirButton(index: index, label: "/Applications (系统根)", path: "/Applications")
                        }
                    }

                    LabeledContent("应用 (.app) 部署目录") {
                        HStack(spacing: 8) {
                            TextField("", text: $vm.batchExecutor.tasks[index].config.installDirectory, prompt: Text("/Applications/Pake"))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11, design: .monospaced))

                            Button("浏览...") {
                                vm.selectInstallDirectory(for: taskId)
                            }
                            .fixedSize()

                            Button {
                                let raw = vm.batchExecutor.tasks[index].config.installDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
                                let expanded = (raw.isEmpty ? "/Applications/Pake" : (raw as NSString).expandingTildeInPath)
                                let url = URL(fileURLWithPath: expanded)
                                try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(url)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .help("在访达中打开部署目录")
                            .fixedSize()
                        }
                    }
                }

                if cfg.hasPackageOutput {
                    LabeledContent(packageDirLabel) {
                        HStack(spacing: 8) {
                            Text(cfg.outputDir.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color(NSColor.textBackgroundColor))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Button("更改...") {
                                vm.selectOutputDirectory(for: taskId)
                            }
                            .fixedSize()

                            Button {
                                NSWorkspace.shared.open(cfg.outputDir)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .help("在访达中打开输出目录")
                            .fixedSize()
                        }
                    }
                }
            }

            if cfg.outputDmg {
                Section("DMG 视觉定制") {
                    DmgCustomizationView(config: $vm.batchExecutor.tasks[index].config)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var emptySelectionView: some View {
        VStack(spacing: 12) {
            Image(systemName: "shippingbox")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text("未选择应用")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("请在左侧选择一个应用或点击左侧「+」新建应用")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statusBadgeColor(_ status: BatchTaskStatus) -> Color {
        switch status {
        case .idle: return .secondary
        case .queued: return .orange
        case .running: return .accentColor
        case .success: return .green
        case .failure: return .red
        }
    }

    private func windowSizePresetButton(index: Int, label: String, width: Int, height: Int) -> some View {
        let isSelected = vm.batchExecutor.tasks[index].config.width == width
            && vm.batchExecutor.tasks[index].config.height == height
        return Button {
            vm.batchExecutor.tasks[index].config.width = width
            vm.batchExecutor.tasks[index].config.height = height
        } label: {
            Text(label)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(isSelected ? Color.accentColor.opacity(0.16) : Color(NSColor.controlBackgroundColor))
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.2), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func presetDirButton(index: Int, label: String, path: String) -> some View {
        let isSelected = vm.batchExecutor.tasks[index].config.installDirectory == path
        return Button {
            vm.batchExecutor.tasks[index].config.installDirectory = path
        } label: {
            Text(label)
                .font(.system(size: 11, weight: isSelected ? .bold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(isSelected ? Color.accentColor.opacity(0.18) : Color(NSColor.controlBackgroundColor))
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
