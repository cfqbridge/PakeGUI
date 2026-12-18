import Foundation
import SwiftUI
import Combine

/// 独立可观察的节流日志缓冲区（仅由 ConsoleLogView 观察，不触发主窗口全量重绘）
@MainActor
public final class PakeLogBuffer: ObservableObject {
    public enum LogKind: Sendable {
        case normal
        case success
        case warning
        case error
        case debug

        public var color: Color {
            switch self {
            case .normal: return .primary
            case .success: return .green
            case .warning: return .orange
            case .error: return .red
            case .debug: return .secondary
            }
        }
    }

    public struct LogEntry: Identifiable, Sendable {
        public let id: Int
        public let text: String
        public let kind: LogKind
    }

    @Published public private(set) var entries: [LogEntry] = []

    private var pending: [LogEntry] = []
    private var nextId: Int = 1
    private var flushTask: Task<Void, Never>?
    private let maxEntries: Int
    private let flushIntervalNanoseconds: UInt64

    public init(maxEntries: Int = 4000, flushIntervalMs: UInt64 = 120) {
        self.maxEntries = maxEntries
        self.flushIntervalNanoseconds = flushIntervalMs * 1_000_000
    }

    public var allLines: [String] {
        (entries + pending).map(\.text)
    }

    public func append(_ text: String) {
        let entry = LogEntry(id: nextId, text: text, kind: Self.classify(text))
        nextId += 1
        pending.append(entry)

        if flushTask == nil {
            let interval = flushIntervalNanoseconds
            flushTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: interval)
                self?.flushNow()
            }
        }
    }

    public func flushNow() {
        flushTask?.cancel()
        flushTask = nil
        guard !pending.isEmpty else { return }

        entries.append(contentsOf: pending)
        pending.removeAll(keepingCapacity: true)

        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
    }

    public func clear() {
        flushTask?.cancel()
        flushTask = nil
        pending.removeAll()
        entries.removeAll()
    }

    private static func classify(_ line: String) -> LogKind {
        if line.contains("✖") || line.contains("[错误]") || line.contains("❌") || line.localizedCaseInsensitiveContains("error:") {
            return .error
        }
        if line.contains("✔") || line.contains("🎉") {
            return .success
        }
        if line.contains("⚠️") || line.contains("[警告]") || line.contains("warning:") {
            return .warning
        }
        if line.contains("[DEBUG]") {
            return .debug
        }
        return .normal
    }
}
