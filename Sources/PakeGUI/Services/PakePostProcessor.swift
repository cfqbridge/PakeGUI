import Foundation
import AppKit

public struct PostProcessResult: Sendable {
    public var installedAppPath: String?
    public var zipArchivePath: String?
    public var finalOutputs: [PakeOutputItem]

    public init(
        installedAppPath: String? = nil,
        zipArchivePath: String? = nil,
        finalOutputs: [PakeOutputItem] = []
    ) {
        self.installedAppPath = installedAppPath
        self.zipArchivePath = zipArchivePath
        self.finalOutputs = finalOutputs
    }
}

@MainActor
public enum PakePostProcessor {
    /// 执行构建完成后的定制 DMG 封装、自动归类部署与 Zip 绿色发布包生成
    public static func process(
        config: PakeConfig,
        outputs: [PakeOutputItem],
        log: (String) -> Void
    ) async -> PostProcessResult {
        var result = PostProcessResult(finalOutputs: outputs)

        // 1. 定位源 .app 路径（若是 DMG 则异步无感挂载提取）
        var sourceAppURL: URL? = nil
        var temporaryMountPoint: URL? = nil

        for item in outputs {
            if item.format.lowercased() == "app" || item.path.hasSuffix(".app") {
                sourceAppURL = URL(fileURLWithPath: item.path)
                break
            }
        }

        // 若直接产物是 DMG，且需要安装或制作 zip，则临时挂载提取 .app
        if sourceAppURL == nil, (config.autoInstall || config.generateZipArchive) {
            if let dmgItem = outputs.first(where: { $0.format.lowercased() == "dmg" || $0.path.hasSuffix(".dmg") }) {
                let dmgURL = URL(fileURLWithPath: dmgItem.path)
                let mount = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PakeGUI_Mount_\(UUID().uuidString)")
                do {
                    try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
                    let attach = await runProcess(
                        executable: "/usr/bin/hdiutil",
                        arguments: ["attach", "-nobrowse", "-readonly", dmgURL.path, "-mountpoint", mount.path]
                    )

                    if attach.code == 0 {
                        temporaryMountPoint = mount
                        let contents = try FileManager.default.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
                        if let app = contents.first(where: { $0.pathExtension.lowercased() == "app" }) {
                            sourceAppURL = app
                        }
                    } else {
                        try? FileManager.default.removeItem(at: mount)
                    }
                } catch {
                    try? FileManager.default.removeItem(at: mount)
                    log("[后期处理] ⚠️ 挂载 DMG 提取 App 失败: \(error.localizedDescription)")
                }
            }
        }

        guard let appURL = sourceAppURL else {
            await cleanupMountPoint(temporaryMountPoint)
            return result
        }

        // 2. 自动安装到指定分类目录 (Auto-Install，带 Bundle ID 防误删校验与同名自动重命名)
        if config.autoInstall {
            let rawDir = config.installDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
            let expandedDir = (rawDir.isEmpty ? "/Applications/Pake" : (rawDir as NSString).expandingTildeInPath)
            let destDirURL = URL(fileURLWithPath: expandedDir)

            log("\n[自动归类] 🚀 正在执行应用部署至指定归类目录: \(destDirURL.path)...")

            do {
                try FileManager.default.createDirectory(at: destDirURL, withIntermediateDirectories: true)

                let target = resolveDestinationAppURL(
                    sourceAppURL: appURL,
                    in: destDirURL,
                    log: log
                )

                if target.shouldTrashExisting {
                    log("[自动归类] ℹ️ 检测到同源历史版本 (\(target.bundleID ?? "unknown"))，正在安全移入废纸篓并更新: \(target.url.path)")
                    do {
                        try FileManager.default.trashItem(at: target.url, resultingItemURL: nil)
                    } catch {
                        // 某些不支持废纸篓的卷回退为直接移除
                        try FileManager.default.removeItem(at: target.url)
                    }
                }

                try FileManager.default.copyItem(at: appURL, to: target.url)
                log("[自动归类] ✔ 部署成功: \(target.url.path)")

                // 刷新 macOS LaunchServices 索引
                NSWorkspace.shared.noteFileSystemChanged(target.url.path)
                log("[自动归类] 💡 已加入系统 Launchpad 启动台与 Spotlight 聚焦搜索，支持随时全局唤醒。")

                result.installedAppPath = target.url.path
            } catch {
                log("[自动归类] ⚠️ 部署至 \(destDirURL.path) 失败 (可能受限于权限): \(error.localizedDescription)。建议使用免提权的 ~/Applications/Pake 目录。")
            }
        }

        // 3. 同时生成发布用 Zip 绿色归档包（后台线程执行 ditto 避免阻塞主线程 UI）
        if config.generateZipArchive {
            let zipName = "\(appURL.deletingPathExtension().lastPathComponent).zip"
            let zipURL = config.outputDir.appendingPathComponent(zipName)

            log("\n[绿色归档] 📦 正在使用 Apple ditto 压缩生成独立发布包: \(zipURL.lastPathComponent)...")

            do {
                if FileManager.default.fileExists(atPath: zipURL.path) {
                    try? FileManager.default.removeItem(at: zipURL)
                }

                let ditto = await runProcess(
                    executable: "/usr/bin/ditto",
                    arguments: ["-c", "-k", "--keepParent", appURL.path, zipURL.path]
                )

                if ditto.code == 0 {
                    let attrs = try FileManager.default.attributesOfItem(atPath: zipURL.path)
                    let size = (attrs[.size] as? Int64) ?? 0
                    let outputItem = PakeOutputItem(path: zipURL.path, sizeBytes: size, format: "zip")
                    result.zipArchivePath = zipURL.path
                    result.finalOutputs.append(outputItem)
                    log("[绿色归档] ✔ 归档生成完成！文件大小: \(outputItem.formattedSize)")
                } else {
                    log("[绿色归档] ⚠️ ditto 压缩退出码非 0 (\(ditto.code)): \(ditto.stderr)")
                }
            } catch {
                log("[绿色归档] ⚠️ 生成 Zip 压缩包失败: \(error.localizedDescription)")
            }
        }

        // 卸载临时挂载点（必须在删除过渡 .app 之前完成）
        await cleanupMountPoint(temporaryMountPoint)

        // 4. 封装专属定制 DMG (当用户选择了自定义视觉主题或自定义卷标时)
        if config.needsCustomDmg {
            let appBaseName = appURL.deletingPathExtension().lastPathComponent
            let dmgURL = config.outputDir.appendingPathComponent("\(appBaseName).dmg")
            let volumeName = config.dmgVolumeName ?? appBaseName

            if let dmgItem = await DmgBuilder.buildCustomDmg(
                appURL: appURL,
                outputDmgURL: dmgURL,
                volumeName: volumeName,
                style: config.dmgStyle,
                customBackgroundPath: config.customDmgBackgroundPath,
                log: log
            ) {
                // 移除中间过渡的 .app 产物记录并清理磁盘上的过渡 .app
                result.finalOutputs.removeAll { $0.path == appURL.path }
                result.finalOutputs.insert(dmgItem, at: 0)
                if FileManager.default.fileExists(atPath: appURL.path) {
                    try? FileManager.default.removeItem(at: appURL)
                    log("[DMG定制] 🧹 已清理中间过渡包: \(appURL.lastPathComponent)")
                }
            }
        }

        return result
    }

    // MARK: - Bundle ID 冲突检测与自动改名

    private static func resolveDestinationAppURL(
        sourceAppURL: URL,
        in destDirURL: URL,
        log: (String) -> Void
    ) -> (url: URL, shouldTrashExisting: Bool, bundleID: String?) {
        let baseName = sourceAppURL.deletingPathExtension().lastPathComponent
        let sourceBundleID = readBundleIdentifier(at: sourceAppURL)
        let primaryURL = destDirURL.appendingPathComponent("\(baseName).app")

        guard FileManager.default.fileExists(atPath: primaryURL.path) else {
            return (primaryURL, false, sourceBundleID)
        }

        let existingBundleID = readBundleIdentifier(at: primaryURL)
        if let srcID = sourceBundleID, !srcID.isEmpty, existingBundleID == srcID {
            return (primaryURL, true, srcID)
        }

        log("[自动归类] ⚠️ 目标目录已存在同名但不同来源的应用 (\(existingBundleID ?? "未知 Bundle ID"))，已保留原应用并自动寻找新名称...")

        var suffix = 2
        while suffix < 1000 {
            let candidate = destDirURL.appendingPathComponent("\(baseName) (\(suffix)).app")
            if !FileManager.default.fileExists(atPath: candidate.path) {
                log("[自动归类] 🔀 自动重命名为: \(candidate.lastPathComponent)")
                return (candidate, false, sourceBundleID)
            }
            let candidateID = readBundleIdentifier(at: candidate)
            if let srcID = sourceBundleID, !srcID.isEmpty, candidateID == srcID {
                log("[自动归类] 🔀 匹配到此前自动重命名的同源副本: \(candidate.lastPathComponent)")
                return (candidate, true, srcID)
            }
            suffix += 1
        }

        let fallback = destDirURL.appendingPathComponent("\(baseName) (\(UUID().uuidString.prefix(4))).app")
        return (fallback, false, sourceBundleID)
    }

    private static func readBundleIdentifier(at appURL: URL) -> String? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String else {
            return nil
        }
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func cleanupMountPoint(_ mount: URL?) async {
        guard let mount else { return }
        _ = await runProcess(
            executable: "/usr/bin/hdiutil",
            arguments: ["detach", mount.path, "-force"]
        )
        try? FileManager.default.removeItem(at: mount)
    }

    private static func runProcess(executable: String, arguments: [String]) async -> (code: Int32, stderr: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                let errPipe = Pipe()
                process.standardOutput = FileHandle.nullDevice
                process.standardError = errPipe
                do {
                    try process.run()
                    process.waitUntilExit()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let errStr = String(data: errData, encoding: .utf8) ?? ""
                    continuation.resume(returning: (process.terminationStatus, errStr))
                } catch {
                    continuation.resume(returning: (-1, error.localizedDescription))
                }
            }
        }
    }
}
