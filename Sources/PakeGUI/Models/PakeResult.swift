import Foundation

public struct PakeOutputItem: Codable, Equatable, Sendable, Identifiable {
    public var id: String { path }
    public let path: String
    public let sizeBytes: Int64?
    public let format: String

    public init(path: String, sizeBytes: Int64? = nil, format: String) {
        self.path = path
        self.sizeBytes = sizeBytes
        self.format = format
    }

    public var formattedSize: String {
        guard let sizeBytes = sizeBytes, sizeBytes > 0 else { return "未知大小" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: sizeBytes)
    }

    public var fileName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

public struct PakeErrorInfo: Codable, Equatable, Sendable {
    public let code: String
    public let message: String
    public let hint: String?

    public init(code: String, message: String, hint: String? = nil) {
        self.code = code
        self.message = message
        self.hint = hint
    }
}

public struct PakeJsonResult: Codable, Equatable, Sendable {
    public let ok: Bool
    public let name: String?
    public let platform: String?
    public let arch: String?
    public let outputs: [PakeOutputItem]
    public let warnings: [String]?
    public let error: PakeErrorInfo?

    public init(
        ok: Bool,
        name: String? = nil,
        platform: String? = nil,
        arch: String? = nil,
        outputs: [PakeOutputItem] = [],
        warnings: [String]? = nil,
        error: PakeErrorInfo? = nil
    ) {
        self.ok = ok
        self.name = name
        self.platform = platform
        self.arch = arch
        self.outputs = outputs
        self.warnings = warnings
        self.error = error
    }
}
