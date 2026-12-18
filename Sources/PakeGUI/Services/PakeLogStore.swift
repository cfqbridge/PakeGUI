import Foundation
import AppKit

/// 本地构建与维护日志持久化管理器（按日落盘至 ~/Library/Logs/PakeGUI/，自动清理 30 天前旧日志）
public final class PakeLogStore: @unchecked Sendable {
    public enum Channel: String, Sendable {
        case build = "build"
        case cli = "cli"
    }

    public static let shared = PakeLogStore()

    public static var logsDirectoryURL: URL {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        return base.appendingPathComponent("Logs/PakeGUI", isDirectory: true)
    }

    private let ioQueue = DispatchQueue(label: "fun.tw93.pakegui.logstore", qos: .utility)
    private let retentionDays: Int = 30
    private var hasPrunedOldLogs = false
    private var openHandles: [Channel: (day: String, handle: FileHandle)] = [:]

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private init() {
        ensureDirectoryExists()
    }

    /// 获取当天指定通道的日志文件路径
    public func currentLogFileURL(channel: Channel = .build) -> URL {
        let day = Self.dayFormatter.string(from: Date())
        return Self.logsDirectoryURL.appendingPathComponent("\(channel.rawValue)-\(day).log")
    }

    /// 写入一行日志（异步串行落盘，不阻塞主线程）
    public func append(_ line: String, channel: Channel = .build) {
        let now = Date()
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.writeRaw(line + "\n", channel: channel, date: now)
        }
    }

    /// 写入会话或任务分隔头，便于事后按次检索
    public func appendSessionHeader(title: String, channel: Channel = .build) {
        let now = Date()
        let stamp = Self.isoFormatter.string(from: now)
        let header = "\n==================== [\(stamp)] \(title) (PakeGUI v\(PakeTaskSuite.currentAppVersion)) ====================\n"
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.writeRaw(header, channel: channel, date: now)
        }
    }

    /// 在访达中打开日志目录（若当天日志文件已存在则直接高亮选中）
    @MainActor
    public func revealLogsInFinder(preferredChannel: Channel = .build) {
        ensureDirectoryExists()
        let todayFile = currentLogFileURL(channel: preferredChannel)
        if FileManager.default.fileExists(atPath: todayFile.path) {
            NSWorkspace.shared.activateFileViewerSelecting([todayFile])
        } else {
            NSWorkspace.shared.open(Self.logsDirectoryURL)
        }
    }

    /// 弹出保存面板导出当前控制台日志快照
    @MainActor
    public func exportLogs(_ lines: [String], suggestedPrefix: String = "pakegui-build") {
        guard !lines.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "导出 PakeGUI 运行日志"
        let day = Self.dayFormatter.string(from: Date())
        panel.nameFieldStringValue = "\(suggestedPrefix)-\(day).log"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.prompt = "导出"

        if panel.runModal() == .OK, let targetURL = panel.url {
            let content = lines.joined(separator: "\n") + "\n"
            try? content.write(to: targetURL, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - 内部文件 I/O

    private func ensureDirectoryExists() {
        try? FileManager.default.createDirectory(at: Self.logsDirectoryURL, withIntermediateDirectories: true)
    }

    private func writeRaw(_ text: String, channel: Channel, date: Date) {
        if !hasPrunedOldLogs {
            ensureDirectoryExists()
            hasPrunedOldLogs = true
            pruneOldLogsIfNeeded(now: date)
        }

        let day = Self.dayFormatter.string(from: date)
        guard let data = text.data(using: .utf8) else { return }

        if let active = openHandles[channel], active.day == day {
            do {
                try active.handle.write(contentsOf: data)
                return
            } catch {
                try? active.handle.close()
                openHandles[channel] = nil
            }
        } else if let stale = openHandles.removeValue(forKey: channel) {
            try? stale.handle.close()
        }

        ensureDirectoryExists()
        let fileURL = Self.logsDirectoryURL.appendingPathComponent("\(channel.rawValue)-\(day).log")
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            openHandles[channel] = (day: day, handle: handle)
        }
    }

    private func pruneOldLogsIfNeeded(now: Date) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: now),
              let files = try? FileManager.default.contentsOfDirectory(
                  at: Self.logsDirectoryURL,
                  includingPropertiesForKeys: [.contentModificationDateKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return
        }

        for url in files where url.pathExtension.lowercased() == "log" {
            if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
               let modified = values.contentModificationDate,
               modified < cutoff {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}
