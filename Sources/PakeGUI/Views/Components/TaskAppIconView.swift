import SwiftUI
import AppKit

/// 为任务列表与窗口预览提供统一的应用图标缩略图：优先读取本地有效图标，否则生成 Mac 风格首字母渐变占位图标。
struct TaskAppIconView: View {
    let iconPath: String?
    let title: String
    var size: CGFloat = 28

    private var validImage: NSImage? {
        guard let raw = iconPath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              FileManager.default.fileExists(atPath: raw) else {
            return nil
        }
        return NSImage(contentsOfFile: raw)
    }

    private var placeholderColors: [Color] {
        let palettes: [[Color]] = [
            [Color(red: 0.24, green: 0.53, blue: 0.96), Color(red: 0.14, green: 0.36, blue: 0.84)],
            [Color(red: 0.55, green: 0.36, blue: 0.96), Color(red: 0.39, green: 0.22, blue: 0.80)],
            [Color(red: 0.16, green: 0.69, blue: 0.58), Color(red: 0.08, green: 0.50, blue: 0.44)],
            [Color(red: 0.94, green: 0.47, blue: 0.22), Color(red: 0.80, green: 0.30, blue: 0.14)],
            [Color(red: 0.88, green: 0.31, blue: 0.53), Color(red: 0.69, green: 0.17, blue: 0.39)],
            [Color(red: 0.23, green: 0.65, blue: 0.84), Color(red: 0.13, green: 0.46, blue: 0.68)]
        ]
        let sum = title.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palettes[abs(sum) % palettes.count]
    }

    private var initialLetter: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first, trimmed != "新应用任务" else {
            return ""
        }
        return String(first).uppercased()
    }

    var body: some View {
        let cornerRadius = size * 0.24
        Group {
            if let img = validImage {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: placeholderColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    if initialLetter.isEmpty {
                        Image(systemName: "globe")
                            .font(.system(size: size * 0.48, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    } else {
                        Text(initialLetter)
                            .font(.system(size: size * 0.48, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 0.5)
        )
    }
}
