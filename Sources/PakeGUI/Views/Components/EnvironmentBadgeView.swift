import SwiftUI

struct EnvironmentBadgeView: View {
    let status: EnvironmentStatus?
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            HStack(spacing: 7) {
                if let status = status {
                    if status.hasUpdate {
                        // 当前安装渠道有可立即安装的更新
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.orange)

                        Text("可升级至 v\(status.channelLatestVersion ?? status.latestPakeVersion ?? "")")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.orange)

                        Text("NEW")
                            .font(.system(size: 8, weight: .black))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .foregroundStyle(.orange)
                    } else if status.isFullyReady {
                        // 完全就绪状态
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)

                        Text("Pake \(status.pakeVersion ?? "")")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)

                        if status.hasUpstreamUpdateOnly, let upstream = status.latestPakeVersion {
                            Text("上游 v\(upstream)")
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.blue.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .foregroundStyle(.blue)
                        } else {
                            Text("已就绪")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    } else if status.isPakeAvailable {
                        // 部分依赖缺失
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 8, height: 8)

                        Text("依赖待完善")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.orange)
                    } else {
                        // 未检测到 Pake
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)

                        Text("未安装 Pake (点击配置)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.red)
                    }
                } else {
                    ProgressView()
                        .controlSize(.mini)
                    Text("检测环境中...")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary.opacity(0.7))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(badgeBackground)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(badgeBorderColor, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(badgeHelpText)
    }

    private var badgeHelpText: String {
        guard let status = status else {
            return "点击打开 Pake CLI 环境诊断与版本升级管理"
        }
        if status.hasUpstreamUpdateOnly, let upstream = status.latestPakeVersion {
            let channelVer = status.channelLatestVersion ?? status.pakeVersion ?? "未知"
            return "上游渠道已发布 v\(upstream)，当前 \(status.installSource.rawValue) 渠道最新为 v\(channelVer)（不同包管理器渠道可能存在版本同步差异）。点击打开维护中心。"
        }
        return "点击打开 Pake CLI 环境诊断与版本升级管理"
    }

    private var badgeBackground: Color {
        if let status = status, status.hasUpdate {
            return Color.orange.opacity(0.12)
        }
        return Color(NSColor.controlBackgroundColor).opacity(0.85)
    }

    private var badgeBorderColor: Color {
        if let status = status, status.hasUpdate {
            return Color.orange.opacity(0.35)
        }
        return Color.secondary.opacity(0.18)
    }
}
