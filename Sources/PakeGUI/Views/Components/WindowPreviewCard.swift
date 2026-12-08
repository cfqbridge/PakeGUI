import SwiftUI
import AppKit

/// 交互式窗口比例与外观实时预览卡片，直观呈现宽高比、标题栏模式与浅/深色主题效果。
struct WindowPreviewCard: View {
    let title: String
    let width: Int
    let height: Int
    let hideTitleBar: Bool
    let darkMode: Bool
    var navigationButtons: Bool = false

    private var safeWidth: Double { Double(max(240, min(width, 3840))) }
    private var safeHeight: Double { Double(max(240, min(height, 2400))) }

    private var previewSize: CGSize {
        let maxBox = CGSize(width: 176, height: 108)
        let ratio = safeWidth / safeHeight
        var w = maxBox.width
        var h = w / ratio
        if h > maxBox.height {
            h = maxBox.height
            w = h * ratio
        }
        return CGSize(width: max(54, w), height: max(42, h))
    }

    private var orientationLabel: String {
        if width > height { return "横屏" }
        if width < height { return "竖屏" }
        return "方形"
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // 桌面背景画布
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: darkMode
                                ? [Color(red: 0.11, green: 0.13, blue: 0.18), Color(red: 0.07, green: 0.09, blue: 0.13)]
                                : [Color(red: 0.89, green: 0.92, blue: 0.97), Color(red: 0.83, green: 0.87, blue: 0.93)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // 等比缩放的迷你应用窗口
                miniWindow
                    .frame(width: previewSize.width, height: previewSize.height)
                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: previewSize)
                    .animation(.easeInOut(duration: 0.2), value: darkMode)
                    .animation(.easeInOut(duration: 0.2), value: hideTitleBar)
            }
            .frame(width: 204, height: 128)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )

            // 底部实时尺寸与模式指标
            HStack(spacing: 6) {
                Text("\(width)×\(height)")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(orientationLabel)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(hideTitleBar ? "沉浸无栏" : "标准标题栏")
                    .font(.system(size: 10))
                    .foregroundStyle(hideTitleBar ? Color.accentColor : .secondary)
            }
        }
    }

    private var miniWindow: some View {
        let canvasBg = darkMode ? Color(red: 0.14, green: 0.16, blue: 0.20) : Color.white
        let barBg = darkMode ? Color(red: 0.19, green: 0.21, blue: 0.26) : Color(red: 0.95, green: 0.96, blue: 0.97)
        let skeletonPrimary = darkMode ? Color.white.opacity(0.14) : Color.black.opacity(0.09)
        let skeletonSecondary = darkMode ? Color.white.opacity(0.07) : Color.black.opacity(0.05)

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(canvasBg)

            VStack(spacing: 0) {
                if !hideTitleBar {
                    // 标准 macOS 标题栏
                    ZStack {
                        barBg
                        HStack(spacing: 3) {
                            trafficLights
                            if navigationButtons {
                                HStack(spacing: 1.5) {
                                    Image(systemName: "chevron.left")
                                    Image(systemName: "chevron.right")
                                }
                                .font(.system(size: 5.5, weight: .semibold))
                                .foregroundStyle(darkMode ? Color.white.opacity(0.6) : Color.black.opacity(0.5))
                                .padding(.leading, 2)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 6)

                        Text(title)
                            .font(.system(size: 7.5, weight: .medium))
                            .foregroundStyle(darkMode ? Color.white.opacity(0.75) : Color.black.opacity(0.65))
                            .lineLimit(1)
                            .padding(.horizontal, navigationButtons ? 38 : 26)
                    }
                    .frame(height: 15)

                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 0.5)
                }

                // 网页内容骨架示意图
                VStack(alignment: .leading, spacing: 4) {
                    if hideTitleBar {
                        // 沉浸模式下：顶部网页导航区域示意
                        HStack(spacing: 4) {
                            Spacer().frame(width: 22)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.accentColor.opacity(0.28))
                                .frame(height: 6)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor.opacity(0.24))
                            .frame(width: previewSize.width * 0.45, height: 6)
                    }

                    RoundedRectangle(cornerRadius: 2)
                        .fill(skeletonPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 8)

                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(skeletonSecondary)
                            .frame(width: previewSize.width * 0.25)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(skeletonSecondary)
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            // 隐藏标题栏时，红黄绿交通灯直接悬浮在页面左上角
            if hideTitleBar {
                trafficLights
                    .padding(.leading, 6)
                    .padding(.top, 5)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(darkMode ? Color.white.opacity(0.16) : Color.black.opacity(0.14), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(darkMode ? 0.45 : 0.16), radius: 6, y: 3)
    }

    private var trafficLights: some View {
        HStack(spacing: 2.5) {
            Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 4.5, height: 4.5)
            Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 4.5, height: 4.5)
            Circle().fill(Color(red: 0.15, green: 0.79, blue: 0.25)).frame(width: 4.5, height: 4.5)
        }
    }
}
