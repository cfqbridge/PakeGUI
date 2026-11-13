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
                        // 发现新版本高亮状态
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.orange)

                        Text("可升级至 v\(status.latestPakeVersion ?? "")")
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

                        Text("已就绪")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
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
        .help("点击打开 Pake CLI 环境诊断与版本升级管理")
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
