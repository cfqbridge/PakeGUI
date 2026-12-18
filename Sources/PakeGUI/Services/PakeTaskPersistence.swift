import Foundation

/// 任务队列本地持久化管理器（默认保存至 ~/Library/Application Support/PakeGUI/tasks.json）
public final class PakeTaskPersistence: Sendable {
    public static let shared = PakeTaskPersistence()

    public let fileURL: URL

    public static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("PakeGUI", isDirectory: true)
            .appendingPathComponent("tasks.json")
    }

    public init(fileURL: URL = PakeTaskPersistence.defaultFileURL) {
        self.fileURL = fileURL
    }

    /// 读取持久化的任务队列，并将残留的 running / queued 状态安全重置为 idle
    public func loadTasks() -> [BatchTask]? {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            return nil
        }

        let decoder = JSONDecoder()
        guard var decoded = try? decoder.decode([BatchTask].self, from: data), !decoded.isEmpty else {
            return nil
        }

        for i in decoded.indices {
            switch decoded[i].status {
            case .running, .queued:
                decoded[i].status = .idle
            case .idle, .success, .failure:
                break
            }
        }
        return decoded
    }

    /// 原子写入任务队列到本地 JSON 文件
    @discardableResult
    public func saveTasks(_ tasks: [BatchTask]) -> Bool {
        let dir = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(tasks)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
