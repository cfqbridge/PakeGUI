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

        // 1. 定位源 .app 路径（若是 DMG 则自动无感挂载提取）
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
                    let attach = Process()
                    attach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                    attach.arguments = ["attach", "-nobrowse", "-readonly", dmgURL.path, "-mountpoint", mount.path]
                    try attach.run()
                    attach.waitUntilExit()

                    if attach.terminationStatus == 0 {
                        temporaryMountPoint = mount
                        let contents = try FileManager.default.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)
                        if let app = contents.first(where: { $0.pathExtension.lowercased() == "app" }) {
                            sourceAppURL = app
                        }
                    }
                } catch {
                    log("[后期处理] ⚠️ 挂载 DMG 提取 App 失败: \(error.localizedDescription)")
                }
            }
        }

        defer {
            // 清理临时挂载点
            if let mount = temporaryMountPoint {
                let detach = Process()
                detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                detach.arguments = ["detach", mount.path, "-force"]
                try? detach.run()
                detach.waitUntilExit()
                try? FileManager.default.removeItem(at: mount)
            }
        }

        guard let appURL = sourceAppURL else {
            return result
        }

        // 2. 自动安装到指定分类目录 (Auto-Install)
        if config.autoInstall {
            let rawDir = config.installDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
            let expandedDir = (rawDir.isEmpty ? "/Applications/Pake" : (rawDir as NSString).expandingTildeInPath)
            let destDirURL = URL(fileURLWithPath: expandedDir)
            let appName = appURL.lastPathComponent
            let destAppURL = destDirURL.appendingPathComponent(appName)

            log("\n[自动归类] 🚀 正在执行应用部署至指定归类目录: \(destDirURL.path)...")

            do {
                try FileManager.default.createDirectory(at: destDirURL, withIntermediateDirectories: true)

                if FileManager.default.fileExists(atPath: destAppURL.path) {
                    log("[自动归类] ℹ️ 检测到已存在历史版本，正在平滑替换: \(destAppURL.path)")
                    try FileManager.default.removeItem(at: destAppURL)
                }

                try FileManager.default.copyItem(at: appURL, to: destAppURL)
                log("[自动归类] ✔ 部署成功: \(destAppURL.path)")

                // 刷新 macOS LaunchServices 索引
                NSWorkspace.shared.noteFileSystemChanged(destAppURL.path)
                log("[自动归类] 💡 已加入系统 Launchpad 启动台与 Spotlight 聚焦搜索，支持随时全局唤醒。")

                result.installedAppPath = destAppURL.path
            } catch {
                log("[自动归类] ⚠️ 部署至 \(destDirURL.path) 失败 (可能受限于权限): \(error.localizedDescription)。建议使用免提权的 ~/Applications/Pake 目录。")
            }
        }

        // 3. 同时生成发布用 Zip 绿色归档包
        if config.generateZipArchive {
            let zipName = "\(appURL.deletingPathExtension().lastPathComponent).zip"
            let zipURL = config.outputDir.appendingPathComponent(zipName)

            log("\n[绿色归档] 📦 正在使用 Apple ditto 压缩生成独立发布包: \(zipURL.lastPathComponent)...")

            do {
                if FileManager.default.fileExists(atPath: zipURL.path) {
                    try? FileManager.default.removeItem(at: zipURL)
                }

                let ditto = Process()
                ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                ditto.arguments = ["-c", "-k", "--keepParent", appURL.path, zipURL.path]
                try ditto.run()
                ditto.waitUntilExit()

                if ditto.terminationStatus == 0 {
                    let attrs = try FileManager.default.attributesOfItem(atPath: zipURL.path)
                    let size = (attrs[.size] as? Int64) ?? 0
                    let outputItem = PakeOutputItem(path: zipURL.path, sizeBytes: size, format: "zip")
                    result.zipArchivePath = zipURL.path
                    result.finalOutputs.append(outputItem)
                    log("[绿色归档] ✔ 归档生成完成！文件大小: \(outputItem.formattedSize)")
                } else {
                    log("[绿色归档] ⚠️ ditto 压缩退出码非 0: \(ditto.terminationStatus)")
                }
            } catch {
                log("[绿色归档] ⚠️ 生成 Zip 压缩包失败: \(error.localizedDescription)")
            }
        }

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
}
