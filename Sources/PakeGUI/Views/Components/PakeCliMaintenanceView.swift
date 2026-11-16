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
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        componentTile(
                            name: "Pake CLI 引擎",
                            statusText: env.isPakeAvailable ? "v\(env.pakeVersion ?? "未知") (\(env.installSource.rawValue))" : "未安装",
                            path: env.pakePath ?? "未找到可执行路径",
                            isHealthy: env.isPakeAvailable,
                            icon: "shippingbox.fill"
                        )

                        componentTile(
                            name: "Node.js 运行时",
                            statusText: env.isNodeAvailable ? "\(env.nodeVersion ?? "已安装")" : "未检测到 Node",
                            path: env.nodePath ?? "/opt/homebrew/bin/node",
                            isHealthy: env.isNodeAvailable,
                            icon: "leaf.fill"
                        )

                        componentTile(
                            name: "Rust / Cargo 编译链",
                            statusText: env.isRustAvailable ? "Cargo \(env.rustVersion ?? "就绪")" : "缺失 Rust 环境",
                            path: env.rustPath ?? "~/.cargo/bin/cargo",
                            isHealthy: env.isRustAvailable,
                            icon: "gearshape.2.fill"
                        )

                        componentTile(
                            name: "Homebrew 包管理器",
                            statusText: env.isBrewAvailable ? "已就绪" : "未检测到 Brew",
                            path: env.brewPath ?? "/opt/homebrew/bin/brew",
                            isHealthy: env.isBrewAvailable,
                            icon: "mug.fill"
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

    private func componentTile(name: String, statusText: String, path: String, isHealthy: Bool, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(isHealthy ? Color.accentColor : Color.red)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.caption.bold())
                    Circle()
                        .fill(isHealthy ? Color.green : Color.red)
                        .frame(width: 6, height: 6)
                }

                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(isHealthy ? Color.primary : Color.red)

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
                        // 有新版本可用
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.title2)
                                .foregroundStyle(.orange)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("发现 Pake CLI 官方新版本：v\(env.latestPakeVersion ?? "")")
                                    .font(.headline)
                                    .foregroundStyle(.orange)
                                Text("当前本地版本为 v\(env.pakeVersion ?? "未知")，建议更新以获取最新特性与 Webview 修复。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.1))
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
                        Text("包管理器维护通道:")
                            .font(.caption.bold())

                        Picker("", selection: $vm.selectedUpgradeMethod) {
                            ForEach(PakeCliManager.UpgradeMethod.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        .pickerStyle(.radioGroup)
                        .labelsHidden()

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
                                    env.hasUpdate ? "立即一键升级至 v\(env.latestPakeVersion ?? "")" : "开始执行环境维护/重装",
                                    systemImage: "arrow.up.circle.fill"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(env.hasUpdate ? Color.orange : Color.accentColor)
                        }

                        if let success = vm.cliManager.successMessage {
                            Label(success, systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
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
