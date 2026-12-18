import Foundation

public enum BatchTaskStatus: Equatable, Sendable, Codable {
    case idle
    case queued
    case running(startedAt: Date)
    case success(outputs: [PakeOutputItem], duration: TimeInterval)
    case failure(message: String, hint: String?)

    public var isTerminal: Bool {
        switch self {
        case .success, .failure: return true
        default: return false
        }
    }

    public var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    public var statusBadgeText: String {
        switch self {
        case .idle: return "就绪"
        case .queued: return "等待中"
        case .running: return "打包中"
        case .success: return "已完成"
        case .failure: return "失败"
        }
    }
}

public struct BatchTask: Identifiable, Equatable, Sendable, Codable {
    public var id: UUID
    public var config: PakeConfig
    public var status: BatchTaskStatus
    public var createdAt: Date
    public var installedAppPath: String?
    public var zipArchivePath: String?
    public var warnings: [String]

    public init(
        id: UUID = UUID(),
        config: PakeConfig = PakeConfig(),
        status: BatchTaskStatus = .idle,
        createdAt: Date = Date(),
        installedAppPath: String? = nil,
        zipArchivePath: String? = nil,
        warnings: [String] = []
    ) {
        self.id = id
        self.config = config
        self.status = status
        self.createdAt = createdAt
        self.installedAppPath = installedAppPath
        self.zipArchivePath = zipArchivePath
        self.warnings = warnings
    }

    private enum CodingKeys: String, CodingKey {
        case id, config, status, createdAt, installedAppPath, zipArchivePath, warnings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.config = try c.decodeIfPresent(PakeConfig.self, forKey: .config) ?? PakeConfig()
        self.status = try c.decodeIfPresent(BatchTaskStatus.self, forKey: .status) ?? .idle
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.installedAppPath = try c.decodeIfPresent(String.self, forKey: .installedAppPath)
        self.zipArchivePath = try c.decodeIfPresent(String.self, forKey: .zipArchivePath)
        self.warnings = try c.decodeIfPresent([String].self, forKey: .warnings) ?? []
    }

    public var displayTitle: String {
        let trimmedName = config.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty { return trimmedName }
        let trimmedUrl = config.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUrl.isEmpty { return trimmedUrl }
        return "新应用任务"
    }

    public var displaySubtitle: String {
        let trimmedUrl = config.url.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedUrl.isEmpty ? "点击配置网址" : trimmedUrl
    }
}

/// 导出任务备份套件数据契约
public struct PakeTaskSuite: Codable {
    public static let currentAppVersion = "1.3.22.3"

    public let suiteName: String
    public let appVersion: String
    public let exportedAt: Date
    public let apps: [PakeConfig]

    public init(apps: [PakeConfig], suiteName: String = "PakeGUI Apps Suite", appVersion: String = PakeTaskSuite.currentAppVersion) {
        self.suiteName = suiteName
        self.appVersion = appVersion
        self.exportedAt = Date()
        self.apps = apps
    }
}
