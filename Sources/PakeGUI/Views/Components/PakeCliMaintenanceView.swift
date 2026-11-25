import SwiftUI
import AppKit

struct PakeCliMaintenanceView: View {
    @ObservedObject var vm: PakeViewModel
    @Binding var isPresented: Bool

    var body: some View {
        VStack(spacing: 0) {
            // 顶部导航与关闭栏
            headerBar
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color(NSColor.windowBackgroundColor))

            Divider()

            ScrollView {
                VStack(spacing: 16) {
                    // 卡片 1：核心编译工具链健康矩阵
                    toolchainOverviewCard

                    // 卡片 2：版本更新与升级中心
                    upgradeActionCard

                    // 卡片 3：维护控制台实时日志
                    terminalLogCard
                }
                .padding(20)
            }
            .background(Color(NSColor.controlBackgroundColor).opacity(0.3))

            Divider()

            // 底部操作栏
            footerBar
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(minWidth: 620, idealWidth: 660, minHeight: 560, idealHeight: 600)
    }

    // MARK: - 顶部标题栏
    private var headerBar: some View {
        HStack {
            Image(systemName: "wrench.and.screwdriver.fill")
                .font(.title2)
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text("Pake CLI 环境维护与升级中心")
                    .font(.headline.bold())
                Text("实时诊断 Node、Rust、Homebrew 与 Pake CLI 工具链，支持一键无缝升级")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                isPresented = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 工具链健康矩阵卡片
    private var toolchainOverviewCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("系统工具链健康矩阵")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        Task {
                            await vm.refreshEnvironment()
                        }
                    } label: {
                        Label("重新检测", systemImage: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.link)
                }

                if let env = vm.envStatus {
                    let nodeHealth: ComponentHealthState = {
                        if !env.isNodeAvailable { return .error }
                        if env.hasNodeVersionWarning { return .warning }
                        return .healthy
                    }()
                    let nodeStatusText: String = {
                        if !env.isNodeAvailable { return "未检测到 Node" }
                        if env.hasNodeVersionWarning {
                            return "\(env.nodeVersion ?? "版本偏低") (需 ≥ v\(env.requiredNodeVersion))"
                        }
                        return env.nodeVersion ?? "已安装"
                    }()

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        componentTile(
                            name: "Pake CLI 引擎",
                            statusText: env.isPakeAvailable ? "v\(env.pakeVersion ?? "未知") (\(env.installSource.rawValue))" : "未安装",
                            path: env.pakePath ?? "未找到可执行路径",
                            health: env.isPakeAvailable ? .healthy : .error,
                            icon: "shippingbox.fill"
                        )

                        componentTile(
                            name: "Node.js 运行时",
                            statusText: nodeStatusText,
                            path: env.nodePath ?? "/opt/homebrew/bin/node",
                            health: nodeHealth,
                            icon: "leaf.fill"
                        )

                        componentTile(
                            name: "Rust / Cargo 编译链",
                            statusText: env.isRustAvailable ? "Cargo \(env.rustVersion ?? "就绪")" : "缺失 Rust 环境",
                            path: env.rustPath ?? "~/.cargo/bin/cargo",
                            health: env.isRustAvailable ? .healthy : .error,
                            icon: "gearshape.2.fill"
                        )

                        componentTile(
                            name: "Homebrew 包管理器",
                            statusText: env.isBrewAvailable ? "已就绪" : "未检测到 Brew",
                            path: env.brewPath ?? "/opt/homebrew/bin/brew",
                            health: env.isBrewAvailable ? .healthy : .error,
                            icon: "mug.fill"
                        )
                    }

                    if let nodeWarning = env.nodeWarningMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text(nodeWarning)
                                .font(.caption)
                                .foregroundStyle(.primary)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                        )
                    }
                } else {
                    HStack {
                        ProgressView()
                            .controlSize(.small)
                        Text("正在进行全链路工具链诊断...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                }
            }
            .padding(10)
        }
    }

    private enum ComponentHealthState {
        case healthy
        case warning
        case error

        var dotColor: Color {
            switch self {
            case .healthy: return .green
            case .warning: return .yellow
            case .error: return .red
            }
        }

        var iconColor: Color {
            switch self {
            case .healthy: return .accentColor
            case .warning: return .orange
            case .error: return .red
            }
        }

        var statusTextColor: Color {
            switch self {
            case .healthy: return .primary
            case .warning: return .orange
            case .error: return .red
            }
        }
    }

    private func componentTile(name: String, statusText: String, path: String, health: ComponentHealthState, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(health.iconColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.caption.bold())
                    Circle()
                        .fill(health.dotColor)
                        .overlay(
                            Circle()
                                .stroke(health == .warning ? Color.orange.opacity(0.65) : Color.clear, lineWidth: 1)
                        )
                        .frame(width: 6, height: 6)
                }

                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(health.statusTextColor)

                Text(path)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
        }
        .padding(8)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    // MARK: - 版本更新与升级中心
    private var upgradeActionCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Text("版本维护与一键更新")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)

                if let env = vm.envStatus {
                    if env.hasUpdate {
                        // 当前安装渠道有可立即安装的更新
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.title2)
                                .foregroundStyle(.orange)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("发现 Pake CLI 新版本：v\(env.channelLatestVersion ?? env.latestPakeVersion ?? "")")
                                    .font(.headline)
                                    .foregroundStyle(.orange)
                                Text("当前本地版本为 v\(env.pakeVersion ?? "未知")（\(env.installSource.rawValue)），建议更新以获取最新特性与 Webview 修复。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if env.hasUpstreamUpdateOnly {
                        // 上游其他渠道已有新版，当前安装渠道尚未同步
                        HStack(spacing: 12) {
                            Image(systemName: "clock.arrow.2.circlepath")
                                .font(.title2)
                                .foregroundStyle(.blue)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("上游已发布 v\(env.latestPakeVersion ?? "")，当前 \(env.installSource.rawValue) 渠道尚未同步")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.blue)
                                Text("当前 \(env.installSource.rawValue) 渠道最新为 v\(env.channelLatestVersion ?? env.pakeVersion ?? "未知")。不同包管理器渠道可能存在数小时版本差异，可稍后重试或按需切换升级通道。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.blue.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if env.isPakeAvailable {
                        // 已是最新
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.title2)
                                .foregroundStyle(.green)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pake CLI 已是官方最新版本 (v\(env.pakeVersion ?? ""))")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.green)
                                Text("当前编译引擎完全满足最佳打包要求，运行状况良好。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.green.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        // 未安装
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.title2)
                                .foregroundStyle(.red)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("未安装 Pake CLI 核心")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.red)
                                Text("请选择下方包管理器，一键安装 Pake CLI 编译引擎。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.red.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    // 升级方法选择
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text("包管理器维护通道:")
                                .font(.caption.bold())

                            Spacer()

                            if env.latestBrewVersion != nil || env.latestNpmVersion != nil {
                                HStack(spacing: 8) {
                                    if let brewVer = env.latestBrewVersion {
                                        Text("Homebrew: v\(brewVer)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(env.hasChannelVersionMismatch ? .orange : .secondary)
                                    }
                                    if let npmVer = env.latestNpmVersion {
                                        Text("npm: v\(npmVer)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        Picker("", selection: $vm.selectedUpgradeMethod) {
                            ForEach(PakeCliManager.UpgradeMethod.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        .pickerStyle(.radioGroup)
                        .labelsHidden()

                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "info.circle")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.top, 1)
                            Text("不同分发渠道（Homebrew 与 npm / pnpm）的版本同步进度可能存在数小时差异；如某渠道暂未同步新版，可稍后再试或切换通道。")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)

                        if vm.selectedUpgradeMethod == .homebrew || vm.selectedUpgradeMethod == .homebrewReinstall {
                            HStack(spacing: 6) {
                                Toggle("启用 Homebrew 隔离模式（仅更新 Pake，不联动升级其他 Brew 软件）", isOn: $vm.isolateBrewUpgrade)
                                    .toggleStyle(.checkbox)
                                    .font(.caption)

                                InfoPopoverButton(
                                    title: "Homebrew 隔离模式说明",
                                    message: "默认模式下 Homebrew 会按标准策略检查并联动升级共享依赖的关联软件（耗时较长）。勾选此项将注入 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 与 HOMEBREW_NO_INSTALL_CLEANUP=1，仅更新 Pake 及其直接依赖。"
                                )
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(.top, 4)

                    // 操作执行按钮
                    let selectedTargetVersion = targetVersion(for: vm.selectedUpgradeMethod, env: env)
                    let selectedHasUpgrade: Bool = {
                        guard let local = env.pakeVersion, let target = selectedTargetVersion else {
                            return env.hasUpdate
                        }
                        return PakeEnvironment.isVersion(local, olderThan: target)
                    }()

                    HStack(spacing: 12) {
                        if vm.cliManager.isRunning {
                            Button(role: .destructive) {
                                vm.cliManager.stop()
                            } label: {
                                Label("中止升级进程", systemImage: "xmark.circle")
                            }
                        } else {
                            Button {
                                vm.executeCliUpgrade()
                            } label: {
                                Label(
                                    selectedHasUpgrade && selectedTargetVersion != nil
                                        ? "立即一键升级至 v\(selectedTargetVersion!)"
                                        : "开始执行环境维护/重装",
                                    systemImage: "arrow.up.circle.fill"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedHasUpgrade ? Color.orange : Color.accentColor)
                        }

                        if let success = vm.cliManager.successMessage {
                            Label(success, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        } else if let notice = vm.cliManager.noticeMessage {
                            Label(notice, systemImage: "info.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.orange)
                        } else if let error = vm.cliManager.errorMessage {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                        }

                        Spacer()
                    }
                    .padding(.top, 4)
                }
            }
            .padding(10)
        }
    }

    // MARK: - 实时维护控制台卡片
    private var terminalLogCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "terminal.fill")
                            .font(.caption)
                        Text("维护与执行控制台")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                    }

                    if vm.cliManager.isRunning {
                        ProgressView()
                            .controlSize(.mini)
                        Text("正在执行 \(vm.cliManager.currentActionTitle)...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        PakeLogStore.shared.revealLogsInFinder(preferredChannel: .cli)
                    } label: {
                        Label("日志目录", systemImage: "folder")
                            .font(.caption)
                    }
                    .buttonStyle(.link)
                    .help("在访达中打开 ~/Library/Logs/PakeGUI/")

                    Button("清空控制台") {
                        vm.cliManager.consoleLogs.removeAll()
                    }
                    .font(.caption)
                    .buttonStyle(.link)
                    .disabled(vm.cliManager.consoleLogs.isEmpty)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        if vm.cliManager.consoleLogs.isEmpty {
                            Text("暂无维护日志。点击「一键升级」或「重新安装」后，将在此流式打印实时输出。")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary.opacity(0.6))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(vm.cliManager.consoleLogs.enumerated()), id: \.offset) { index, log in
                                    Text(log)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(logTextColor(for: log))
                                        .textSelection(.enabled)
                                        .id(index)
                                }
                            }
                            .padding(8)
                        }
                    }
                    .frame(height: 150)
                    .background(Color.black.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onChange(of: vm.cliManager.consoleLogs.count) {
                        if let lastIndex = vm.cliManager.consoleLogs.indices.last {
                            proxy.scrollTo(lastIndex, anchor: .bottom)
                        }
                    }
                }
            }
            .padding(10)
        }
    }

    private func targetVersion(for method: PakeCliManager.UpgradeMethod, env: EnvironmentStatus) -> String? {
        switch method {
        case .homebrew, .homebrewReinstall:
            return env.latestBrewVersion
        case .npm, .pnpm:
            return env.latestNpmVersion
        }
    }

    private func logTextColor(for log: String) -> Color {
        if log.contains("❌") || log.contains("⚠️") || log.contains("[STDERR]") {
            return Color.red.opacity(0.9)
        } else if log.contains("🎉") || log.contains("退出码: 0") {
            return Color.green
        } else if log.contains("🚀") || log.contains("ℹ️") {
            return Color.cyan
        }
        return Color.white.opacity(0.85)
    }

    // MARK: - 底部操作栏
    private var footerBar: some View {
        HStack {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
            Text("升级成功后，可直接在主界面使用「一键重构全部应用」，用最新引擎重构打包。")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button("完成") {
                isPresented = false
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
    }
}
