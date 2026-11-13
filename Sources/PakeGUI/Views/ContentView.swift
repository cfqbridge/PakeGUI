import SwiftUI
import AppKit

struct ContentView: View {
    @StateObject private var vm = PakeViewModel()

    var body: some View {
        VStack(spacing: 0) {
            // 顶部导航与快捷操作栏
            topToolbar
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // 核心主区：左侧任务列表 + 右侧完整配置面板
            HSplitView {
                // 左侧任务侧边栏
                taskSidebar
                    .frame(minWidth: 210, idealWidth: 230, maxWidth: 280)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.4))

                // 右侧完整配置面板
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let selectedId = vm.selectedTaskId,
                           let index = vm.batchExecutor.tasks.firstIndex(where: { $0.id == selectedId }) {
                            taskDetailView(index: index)
                        } else {
                            emptySelectionView
                        }
                    }
                    .padding(20)
                }
                .frame(minWidth: 480, maxWidth: .infinity)
                .background(Color(NSColor.windowBackgroundColor))
            }

            Divider()

            // 底部折叠终端日志控制台
            ConsoleLogView(
                logs: vm.batchExecutor.batchLogs,
                onClear: { vm.clearLogs() },
                isExpanded: $vm.isLogExpanded
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(minWidth: 800, minHeight: 640)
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

    // MARK: - 顶部工具栏
    private var topToolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "shippingbox.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text("PakeGUI")
                        .font(.headline.bold())
                    Text("网页原生应用工作台")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // 操作组
            HStack(spacing: 8) {
                Button {
                    vm.addNewTask()
                } label: {
                    Label("新建应用", systemImage: "plus")
                }

                Menu {
                    Button("从备份文件导入 (.json)...") {
                        vm.importFromFile()
                    }
                    Button("粘贴网址清单 / JSON 备份...") {
                        vm.importSheetInput = ""
                        vm.isShowingImportSheet = true
                    }
                } label: {
                    Label("导入", systemImage: "square.and.arrow.down")
                }
                .menuStyle(.borderedButton)

                Button {
                    vm.exportSuite()
                } label: {
                    Label("导出备份...", systemImage: "square.and.arrow.up")
                }
                .help("导出当前所有应用配置为 JSON 备份清单")

                Divider()
                    .frame(height: 18)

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
            }

            Spacer()

            EnvironmentBadgeView(status: vm.envStatus) {
                vm.isShowingMaintenanceSheet = true
            }
        }
    }

    // MARK: - 左侧任务侧边栏
    private var taskSidebar: some View {
        VStack(spacing: 0) {
            // 列表头部统计
            HStack {
                Text("应用清单 (\(vm.batchExecutor.tasks.count))")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                if vm.batchExecutor.completedSuccessCount > 0 {
                    Text("已完成: \(vm.batchExecutor.completedSuccessCount)")
                        .font(.caption2)
                        .foregroundStyle(.green)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Divider()

            // 任务滚动列表
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(vm.batchExecutor.tasks) { task in
                        taskSidebarRow(task)
                    }
                }
                .padding(8)
            }

            Divider()

            // 列表底栏
            HStack {
                Button {
                    vm.addNewTask()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("添加新应用")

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
        let isSelected = vm.selectedTaskId == task.id
        let isRunningCurrent = vm.batchExecutor.currentRunningTaskId == task.id

        Button {
            vm.selectedTaskId = task.id
        } label: {
            HStack(spacing: 10) {
                // 状态图标
                taskStatusIcon(task.status, isRunning: isRunningCurrent)
                    .frame(width: 14)

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(task.displayTitle)
                            .font(.subheadline.bold())
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .lineLimit(1)
                        Spacer()
                        Text(task.config.targetFormat.rawValue.uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(isSelected ? Color.white.opacity(0.2) : Color.secondary.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    }

                    Text(task.displaySubtitle)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? Color.white.opacity(0.8) : Color.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isSelected ? Color.accentColor : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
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

    // MARK: - 右侧详情配置面板
    @ViewBuilder
    private func taskDetailView(index: Int) -> some View {
        let task = vm.batchExecutor.tasks[index]
        let isCurrentRunning = vm.batchExecutor.currentRunningTaskId == task.id

        VStack(alignment: .leading, spacing: 18) {
            // 任务顶部状态与操作条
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
                    HStack(spacing: 10) {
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
            .padding(.bottom, 4)

            // 卡片 1：核心目标配置
            GroupBox {
                VStack(alignment: .leading, spacing: 14) {
                    Text("应用核心信息")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)

                    // 网址输入
                    VStack(alignment: .leading, spacing: 4) {
                        Text("网页地址 (URL)")
                            .font(.caption.bold())
                        HStack {
                            TextField("https://example.com", text: $vm.batchExecutor.tasks[index].config.url)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: vm.batchExecutor.tasks[index].config.url) { _, newValue in
                                    vm.autoFillAppName(for: task.id, from: newValue)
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

                    // 应用名称 与 应用版本号 (并排排布)
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("应用名称")
                                .font(.caption.bold())
                            TextField("例如 GitHub", text: $vm.batchExecutor.tasks[index].config.name)
                                .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("应用版本号")
                                    .font(.caption.bold())

                                Spacer()

                                if let pakeVer = vm.envStatus?.pakeVersion, !pakeVer.isEmpty,
                                   vm.batchExecutor.tasks[index].config.appVersion != pakeVer {
                                    Button("设为 Pake 版本 (\(pakeVer))") {
                                        vm.batchExecutor.tasks[index].config.appVersion = pakeVer
                                    }
                                    .font(.caption2)
                                    .buttonStyle(.link)
                                }
                            }

                            TextField(vm.envStatus?.pakeVersion ?? "3.18.0", text: $vm.batchExecutor.tasks[index].config.appVersion)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                        }
                    }

                    // 图标选择器
                    VStack(alignment: .leading, spacing: 4) {
                        Text("应用图标")
                            .font(.caption.bold())
                        IconPickerView(iconPath: $vm.batchExecutor.tasks[index].config.iconPath)
                    }
                }
                .padding(8)
            }

            // 卡片 2：窗口与外观设置
            GroupBox {
                VStack(alignment: .leading, spacing: 14) {
                    Text("窗口与外观参数")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)

                    HStack(spacing: 20) {
                        HStack(spacing: 6) {
                            Text("宽:")
                                .font(.caption.bold())
                                .fixedSize()
                            TextField("1200", value: $vm.batchExecutor.tasks[index].config.width, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                            Text("px")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize()
                        }

                        HStack(spacing: 6) {
                            Text("高:")
                                .font(.caption.bold())
                                .fixedSize()
                            TextField("780", value: $vm.batchExecutor.tasks[index].config.height, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                            Text("px")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize()
                        }

                        Button("恢复默认尺寸") {
                            vm.batchExecutor.tasks[index].config.width = 1200
                            vm.batchExecutor.tasks[index].config.height = 780
                        }
                        .font(.caption)
                        .buttonStyle(.link)
                        .fixedSize()

                        Spacer()
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 24) {
                            Toggle("隐藏标题栏 (沉浸式外观)", isOn: $vm.batchExecutor.tasks[index].config.hideTitleBar)
                                .toggleStyle(.checkbox)
                                .fixedSize()

                            Toggle("深色模式", isOn: $vm.batchExecutor.tasks[index].config.darkMode)
                                .toggleStyle(.checkbox)
                                .fixedSize()
                        }

                        Toggle("详细调试日志 (Verbose 输出)", isOn: $vm.batchExecutor.tasks[index].config.verboseDebug)
                            .toggleStyle(.checkbox)
                            .fixedSize()
                    }
                }
                .padding(8)
            }

            // 卡片 3：高级选项与网页注入 (折叠护栏与教学提示)
            AdvancedOptionsView(config: $vm.batchExecutor.tasks[index].config)

            // 卡片 4：构建输出与自动归类设置
            GroupBox {
                VStack(alignment: .leading, spacing: 14) {
                    Text("构建输出与自动归类")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)

                    HStack(spacing: 20) {
                        Text("产物格式:")
                            .font(.caption.bold())
                            .fixedSize()

                        Picker("", selection: $vm.batchExecutor.tasks[index].config.targetFormat) {
                            ForEach(PakeTargetFormat.allCases) { format in
                                Text(format.displayName).tag(format)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 240)

                        Spacer()
                    }

                    Toggle("同时生成发布用 .zip 绿色归档包 (便于分发或上传 Releases)", isOn: $vm.batchExecutor.tasks[index].config.generateZipArchive)
                        .toggleStyle(.checkbox)
                        .fixedSize()

                    if vm.batchExecutor.tasks[index].config.targetFormat == .dmg {
                        Divider()
                        DmgCustomizationView(config: $vm.batchExecutor.tasks[index].config)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("输出目标目录:")
                            .font(.caption.bold())

                        HStack(spacing: 8) {
                            Text(vm.batchExecutor.tasks[index].config.outputDir.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color(NSColor.textBackgroundColor))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Button("更改目录...") {
                                vm.selectOutputDirectory(for: task.id)
                            }
                            .fixedSize()

                            Button {
                                NSWorkspace.shared.open(vm.batchExecutor.tasks[index].config.outputDir)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                            }
                            .help("在访达中打开此目录")
                            .fixedSize()
                        }
                    }

                    Divider()

                    // 自动归类安装到指定目录
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("构建完成后自动安装部署至分类目录", isOn: $vm.batchExecutor.tasks[index].config.autoInstall)
                            .toggleStyle(.checkbox)
                            .font(.subheadline.bold())

                        if vm.batchExecutor.tasks[index].config.autoInstall {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("选择或指定分类归类目录:")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 8) {
                                    presetDirButton(index: index, label: "/Applications/Pake (推荐)", path: "/Applications/Pake")
                                    presetDirButton(index: index, label: "~/Applications/Pake (免提权)", path: "~/Applications/Pake")
                                    presetDirButton(index: index, label: "/Applications (系统根)", path: "/Applications")
                                }

                                HStack(spacing: 8) {
                                    TextField("/Applications/Pake", text: $vm.batchExecutor.tasks[index].config.installDirectory)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 11, design: .monospaced))

                                    Button("浏览...") {
                                        vm.selectInstallDirectory(for: task.id)
                                    }
                                    .controlSize(.small)
                                }

                                Text("💡 提示：将自动创建目标分类子目录并平滑替换旧版本，自动加入 macOS 启动台与 Spotlight 聚焦搜索，免去手动拖拽。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .background(Color.accentColor.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
                .padding(8)
            }

            // 结果与产物卡片
            ResultBannerView(task: task) {
                withAnimation {
                    vm.isLogExpanded = true
                }
            }
        }
    }

    private var emptySelectionView: some View {
        VStack(spacing: 12) {
            Image(systemName: "shippingbox")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text("未选择应用")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("请在左侧选择一个应用或点击顶部「+ 新建应用」")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 80)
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
