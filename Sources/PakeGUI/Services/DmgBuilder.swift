import Foundation
import AppKit

@MainActor
public enum DmgBuilder {
    /// 生成定制背景的 DMG 安装包
    public static func buildCustomDmg(
        appURL: URL,
        outputDmgURL: URL,
        volumeName: String,
        style: DmgBackgroundStyle,
        customBackgroundPath: String?,
        log: (String) -> Void
    ) async -> PakeOutputItem? {
        let workDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("PakeGUI_DmgBuild_\(UUID().uuidString)")
        let stagingDir = workDir.appendingPathComponent("staging")
        let bgDir = stagingDir.appendingPathComponent(".background")
        let bgFile = bgDir.appendingPathComponent("background.png")
        let rwDmg = workDir.appendingPathComponent("temp_rw.dmg")
        let mountPoint = workDir.appendingPathComponent("mount")

        let appFileName = appURL.lastPathComponent
        let appDisplayName = appURL.deletingPathExtension().lastPathComponent
        let cleanVolName = volumeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? appDisplayName
            : volumeName.trimmingCharacters(in: .whitespacesAndNewlines)

        defer {
            // 清理临时工作目录
            try? FileManager.default.removeItem(at: workDir)
        }

        do {
            try FileManager.default.createDirectory(at: bgDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)

            // 1. 生成或拷贝背景图 (1360x840 Retina)
            log("[DMG定制] 🎨 正在渲染 DMG 视觉背景 (\(style.displayName))...")
            let bgRendered = renderBackgroundImage(
                style: style,
                appName: appDisplayName,
                customPath: customBackgroundPath,
                to: bgFile
            )
            if !bgRendered {
                log("[DMG定制] ⚠️ 背景图渲染失败，将自动降级为现代浅色极简预设。")
                _ = renderBackgroundImage(style: .modernLight, appName: appDisplayName, customPath: nil, to: bgFile)
            }

            // 2. 拷贝 App 与创建 Applications 替身软链
            let stagedApp = stagingDir.appendingPathComponent(appFileName)
            try FileManager.default.copyItem(at: appURL, to: stagedApp)

            let appsSymlink = stagingDir.appendingPathComponent("Applications")
            try FileManager.default.createSymbolicLink(atPath: appsSymlink.path, withDestinationPath: "/Applications")

            // 3. 创建可读写临时 DMG
            log("[DMG定制] 💿 正在初始化 DMG 磁盘映像 (卷标: \(cleanVolName))...")
            let createRes = await runProcess(
                executable: "/usr/bin/hdiutil",
                arguments: [
                    "create",
                    "-srcfolder", stagingDir.path,
                    "-volname", cleanVolName,
                    "-fs", "HFS+",
                    "-fsargs", "-c c=64,a=16,e=16",
                    "-format", "UDRW",
                    "-ov",
                    rwDmg.path
                ]
            )
            guard createRes.code == 0 else {
                log("[DMG定制] ❌ hdiutil create 失败 (退出码: \(createRes.code)): \(createRes.stderr)")
                return nil
            }

            // 4. 挂载到系统 /Volumes/ 并通过 Finder AppleScript 写入 .DS_Store 视图排版
            let attachRes = await runProcess(
                executable: "/usr/bin/hdiutil",
                arguments: [
                    "attach",
                    "-readwrite",
                    "-noverify",
                    "-noautoopen",
                    "-plist",
                    rwDmg.path
                ]
            )
            guard attachRes.code == 0 else {
                log("[DMG定制] ❌ hdiutil attach 失败 (退出码: \(attachRes.code)): \(attachRes.stderr)")
                return nil
            }

            let attachInfo = parseAttachPlist(attachRes.stdout)
            let mountedDiskPath = attachInfo.mountPoint ?? "/Volumes/\(cleanVolName)"
            let mountedDiskName = URL(fileURLWithPath: mountedDiskPath).lastPathComponent
            let detachTarget = attachInfo.devEntry ?? mountedDiskPath

            // 留出 0.5 秒让 Finder 识别刚挂载的卷
            try? await Task.sleep(nanoseconds: 500_000_000)

            log("[DMG定制] 📐 正在配置 Retina 大图标排版与背景绑定 (卷: \(mountedDiskName))...")
            let script = """
            tell application "Finder"
                tell disk "\(escapeAppleScript(mountedDiskName))"
                    open
                    set current view of container window to icon view
                    set toolbar visible of container window to false
                    set statusbar visible of container window to false
                    set the bounds of container window to {300, 200, 980, 620}
                    set viewOptions to the icon view options of container window
                    set arrangement of viewOptions to not arranged
                    set icon size of viewOptions to 128
                    set background picture of viewOptions to file ".background:background.png"
                    set position of item "\(escapeAppleScript(appFileName))" of container window to {185, 225}
                    set position of item "Applications" of container window to {495, 225}
                    close
                    open
                    update without registering applications
                    delay 1
                    close
                end tell
            end tell
            """

            let osaRes = await runProcess(
                executable: "/usr/bin/osascript",
                arguments: ["-e", script]
            )
            if osaRes.code != 0 {
                let errDetail = osaRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                log("[DMG定制] ⚠️ Finder 排版脚本返回非 0 (\(osaRes.code)): \(errDetail)")
            }

            // 5. 卸载并压缩为最终只读 UDZO DMG
            _ = await runProcess(executable: "/bin/sync", arguments: [])
            var detachRes = await runProcess(executable: "/usr/bin/hdiutil", arguments: ["detach", detachTarget])
            if detachRes.code != 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                detachRes = await runProcess(executable: "/usr/bin/hdiutil", arguments: ["detach", detachTarget, "-force"])
            }

            if FileManager.default.fileExists(atPath: outputDmgURL.path) {
                try? FileManager.default.removeItem(at: outputDmgURL)
            }

            log("[DMG定制] 📦 正在高压缩比封装最终 DMG: \(outputDmgURL.lastPathComponent)...")
            let convertRes = await runProcess(
                executable: "/usr/bin/hdiutil",
                arguments: [
                    "convert",
                    rwDmg.path,
                    "-format", "UDZO",
                    "-imagekey", "zlib-level=9",
                    "-ov",
                    "-o", outputDmgURL.path
                ]
            )
            guard convertRes.code == 0 else {
                log("[DMG定制] ❌ hdiutil convert 失败 (退出码: \(convertRes.code)): \(convertRes.stderr)")
                return nil
            }

            let attrs = try FileManager.default.attributesOfItem(atPath: outputDmgURL.path)
            let size = (attrs[.size] as? Int64) ?? 0
            let item = PakeOutputItem(path: outputDmgURL.path, sizeBytes: size, format: "dmg")
            log("[DMG定制] ✔ 专属定制 DMG 封装完成！大小: \(item.formattedSize)")
            return item
        } catch {
            log("[DMG定制] ❌ DMG 封装过程异常: \(error.localizedDescription)")
            return nil
        }
    }

    /// 渲染 2x Retina (1360x840) 背景图片到指定 PNG 路径
    public static func renderBackgroundImage(
        style: DmgBackgroundStyle,
        appName: String,
        customPath: String?,
        to destinationURL: URL
    ) -> Bool {
        let widthPt: CGFloat = 680
        let heightPt: CGFloat = 420
        let scale: CGFloat = 2

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(widthPt * scale),
            pixelsHigh: Int(heightPt * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return false
        }
        rep.size = NSSize(width: widthPt, height: heightPt)

        NSGraphicsContext.saveGraphicsState()
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return false
        }
        NSGraphicsContext.current = ctx
        let rect = NSRect(x: 0, y: 0, width: widthPt, height: heightPt)

        switch style {
        case .custom:
            if let path = customPath?.trimmingCharacters(in: .whitespacesAndNewlines),
               !path.isEmpty,
               let customImg = NSImage(contentsOfFile: path) {
                // 等比铺满居中裁剪绘制
                let imgSize = customImg.size
                if imgSize.width > 0 && imgSize.height > 0 {
                    let scaleX = rect.width / imgSize.width
                    let scaleY = rect.height / imgSize.height
                    let fillScale = max(scaleX, scaleY)
                    let drawW = imgSize.width * fillScale
                    let drawH = imgSize.height * fillScale
                    let drawRect = NSRect(
                        x: (rect.width - drawW) / 2,
                        y: (rect.height - drawH) / 2,
                        width: drawW,
                        height: drawH
                    )
                    customImg.draw(in: drawRect, from: .zero, operation: .copy, fraction: 1.0)
                    NSGraphicsContext.restoreGraphicsState()
                    if let pngData = rep.representation(using: .png, properties: [:]) {
                        return (try? pngData.write(to: destinationURL)) != nil
                    }
                    return false
                }
            }
            // 若自定义图片无效，回退到现代浅色预设
            drawPresetTheme(isDark: false, appName: appName, rect: rect)

        case .darkMinimal:
            drawPresetTheme(isDark: true, appName: appName, rect: rect)

        case .modernLight, .pakeDefault:
            drawPresetTheme(isDark: false, appName: appName, rect: rect)
        }

        NSGraphicsContext.restoreGraphicsState()
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            return false
        }
        return (try? pngData.write(to: destinationURL)) != nil
    }

    private static func drawPresetTheme(isDark: Bool, appName: String, rect: NSRect) {
        // 1. 背景渐变
        let topColor = isDark
            ? NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.16, alpha: 1.0)
            : NSColor(calibratedRed: 0.97, green: 0.98, blue: 0.99, alpha: 1.0)
        let bottomColor = isDark
            ? NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.24, alpha: 1.0)
            : NSColor(calibratedRed: 0.89, green: 0.91, blue: 0.94, alpha: 1.0)

        let gradient = NSGradient(starting: bottomColor, ending: topColor)
        gradient?.draw(in: rect, angle: 90)

        // 2. 顶部居中标题与副标题（AppKit y 轴自底向上，height=420）
        let titleColor = isDark
            ? NSColor(calibratedWhite: 0.97, alpha: 1.0)
            : NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.23, alpha: 1.0)
        let subtitleColor = isDark
            ? NSColor(calibratedRed: 0.58, green: 0.64, blue: 0.72, alpha: 1.0)
            : NSColor(calibratedRed: 0.39, green: 0.45, blue: 0.55, alpha: 1.0)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
            .foregroundColor: titleColor,
            .paragraphStyle: paragraph
        ]
        let title = "Drag \(appName) to Applications" as NSString
        title.draw(in: NSRect(x: 40, y: 342, width: rect.width - 80, height: 34), withAttributes: titleAttrs)

        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: subtitleColor,
            .paragraphStyle: paragraph
        ]
        let subtitle = "拖动应用图标至右侧文件夹即可完成安装" as NSString
        subtitle.draw(in: NSRect(x: 40, y: 316, width: rect.width - 80, height: 22), withAttributes: subAttrs)

        // 3. 中央优雅指引箭头（Finder y=225 对应 AppKit y=195）
        let arrowColor = isDark
            ? NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.9)
            : NSColor(calibratedRed: 0.39, green: 0.45, blue: 0.55, alpha: 0.75)

        let arrowY: CGFloat = 195
        let startX: CGFloat = 285
        let endX: CGFloat = 395

        let path = NSBezierPath()
        path.lineWidth = 2.5
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: NSPoint(x: startX, y: arrowY))
        path.line(to: NSPoint(x: endX, y: arrowY))

        // 箭头双翼
        path.move(to: NSPoint(x: endX - 10, y: arrowY + 8))
        path.line(to: NSPoint(x: endX, y: arrowY))
        path.line(to: NSPoint(x: endX - 10, y: arrowY - 8))

        arrowColor.setStroke()
        path.stroke()
    }

    private static func parseAttachPlist(_ data: Data) -> (mountPoint: String?, devEntry: String?) {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            return (nil, nil)
        }
        var mountPoint: String? = nil
        var devEntry: String? = nil
        for entity in entities {
            if let mp = entity["mount-point"] as? String {
                mountPoint = mp
            }
            if devEntry == nil, let dev = entity["dev-entry"] as? String {
                devEntry = dev
            }
        }
        return (mountPoint, devEntry)
    }

    private static func escapeAppleScript(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func runProcess(executable: String, arguments: [String]) async -> (code: Int32, stdout: Data, stderr: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe
                do {
                    try process.run()
                    process.waitUntilExit()
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let errStr = String(data: errData, encoding: .utf8) ?? ""
                    continuation.resume(returning: (process.terminationStatus, outData, errStr))
                } catch {
                    continuation.resume(returning: (-1, Data(), error.localizedDescription))
                }
            }
        }
    }
}
