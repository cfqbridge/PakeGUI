import SwiftUI
import AppKit

struct ResultBannerView: View {
    let task: BatchTask
    let onShowLogs: () -> Void

    var body: some View {
        switch task.status {
        case .idle, .queued, .running:
            EmptyView()

        case .success(let outputs, let duration):
            VStack(alignment: .leading, spacing: 12) {
                // 顶部状态提示
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.title2)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("构建成功！")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("耗时: \(String(format: "%.1f", duration))s")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("产物已就绪，可直接在访达查看或启动")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }

                // 若开启了自动归类部署并成功安装，显示专属启动卡片
                if let installedPath = task.installedAppPath {
                    HStack(spacing: 10) {
                        Image(systemName: "shippingbox.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("已自动部署至分类目录")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.primary)

                                Text("已加入启动台与聚焦")
                                    .font(.system(size: 9, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.green.opacity(0.18))
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                    .foregroundStyle(.green)
                            }

                            Text(installedPath)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Button {
                            NSWorkspace.shared.open(URL(fileURLWithPath: installedPath))
                        } label: {
                            Label("立即启动", systemImage: "play.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button {
                            revealInFinder(path: installedPath)
                        } label: {
                            Label("定位", systemImage: "folder")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(10)
                    .background(Color.accentColor.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.accentColor.opacity(0.25), lineWidth: 1)
                    )
                }

                // 产物文件列表
                ForEach(outputs) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.fileName)
                                    .font(.subheadline.bold())

                                Text(item.format.uppercased())
                                    .font(.system(size: 9, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.secondary.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                    .foregroundStyle(.secondary)
                            }

                            Text(item.formattedSize)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            revealInFinder(path: item.path)
                        } label: {
                            Label("在访达中显示", systemImage: "folder")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(10)
                    .background(Color(NSColor.textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(14)
            .background(Color.green.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.green.opacity(0.25), lineWidth: 1)
            )

        case .failure(let message, let hint):
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                        .font(.title3)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("打包未完成")
                            .font(.headline)
                            .foregroundStyle(.red)

                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(.primary)

                        if let hint = hint, !hint.isEmpty {
                            Text("💡 提示: \(hint)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                        }
                    }

                    Spacer()

                    Button {
                        onShowLogs()
                    } label: {
                        Text("查看控制台日志")
                    }
                    .controlSize(.small)
                }
            }
            .padding(14)
            .background(Color.red.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.red.opacity(0.3), lineWidth: 1)
            )
        }
    }

    private func revealInFinder(path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
