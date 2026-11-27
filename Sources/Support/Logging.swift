import Foundation
import OSLog

/// Central logging: Apple unified logging for Console/`log show` plus a
/// rotating text file that can be exported from Settings.
nonisolated enum Log {
    private static let subsystem = "eu.ladepilot.app"

    static let app = Category(name: "app", logger: Logger(subsystem: subsystem, category: "app"))
    static let auth = Category(name: "auth", logger: Logger(subsystem: subsystem, category: "auth"))
    static let api = Category(name: "api", logger: Logger(subsystem: subsystem, category: "api"))
    static let charge = Category(name: "charge", logger: Logger(subsystem: subsystem, category: "charge"))
    static let stripe = Category(name: "stripe", logger: Logger(subsystem: subsystem, category: "stripe"))
    static let map = Category(name: "map", logger: Logger(subsystem: subsystem, category: "map"))
    static let session = Category(name: "session", logger: Logger(subsystem: subsystem, category: "session"))
    static let liveActivity = Category(name: "liveactivity", logger: Logger(subsystem: subsystem, category: "liveactivity"))
    static let scanner = Category(name: "scanner", logger: Logger(subsystem: subsystem, category: "scanner"))
    static let share = Category(name: "share", logger: Logger(subsystem: subsystem, category: "share"))

    /// Unit tests run in the app host; keep their mock traffic out of the real log.
    static let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    struct Category: Sendable {
        let name: String
        let logger: Logger

        func debug(_ message: String) {
            logger.debug("\(message, privacy: .public)")
            write(level: "DEBUG", message)
        }

        func info(_ message: String) {
            logger.info("\(message, privacy: .public)")
            write(level: "INFO", message)
        }

        func notice(_ message: String) {
            logger.notice("\(message, privacy: .public)")
            write(level: "NOTICE", message)
        }

        func error(_ message: String) {
            logger.error("\(message, privacy: .public)")
            write(level: "ERROR", message)
        }

        private func write(level: String, _ message: String) {
            guard !Log.isRunningUnitTests else { return }
            DebugLog.shared.write(level: level, category: name, message: message)
        }
    }

    static func describe(_ error: Error) -> String {
        let type = String(describing: type(of: error))
        let description = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return "\(type): \(description)"
    }

    static func truncate(_ text: String, limit: Int = 2_000) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "…"
    }
}

/// Appends to a size-limited text log in Application Support. All file access
/// happens on one serial queue, so callers may log from any actor.
nonisolated final class DebugLog: @unchecked Sendable {
    static let shared = DebugLog()

    private let queue = DispatchQueue(label: "eu.ladepilot.debuglog")
    private let fileURL: URL
    private let oldURL: URL
    private let maxBytes: UInt64
    private let formatter = ISO8601DateFormatter()
    private var handle: FileHandle?
    private var size: UInt64 = 0

    init(directory: URL? = nil, maxBytes: UInt64 = 1_000_000) {
        self.maxBytes = maxBytes
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let root = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        let base = directory ?? root.appendingPathComponent("LadePilot", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("debug.log")
        oldURL = base.appendingPathComponent("debug.old.log")

        if !FileManager.default.fileExists(atPath: fileURL.path) {
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: fileURL)
        size = handle?.seekToEndOfFile() ?? 0
    }

    func write(level: String, category: String, message: String) {
        queue.async { [weak self] in
            guard let self else { return }
            let singleLine = message.replacingOccurrences(of: "\n", with: " | ")
            let line = "\(self.formatter.string(from: Date())) [\(level)] [\(category)] \(singleLine)\n"
            guard let data = line.data(using: .utf8) else { return }
            if self.size > 0, self.size + UInt64(data.count) > self.maxBytes {
                self.rotate()
            }
            try? self.handle?.write(contentsOf: data)
            self.size += UInt64(data.count)
        }
    }

    /// Oldest file first; both files exist only after a rotation.
    func exportURLs() -> [URL] {
        queue.sync {
            try? handle?.synchronize()
            return [oldURL, fileURL].filter { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    private func rotate() {
        try? handle?.close()
        try? FileManager.default.removeItem(at: oldURL)
        try? FileManager.default.moveItem(at: fileURL, to: oldURL)
        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        handle = try? FileHandle(forWritingTo: fileURL)
        size = 0
    }
}
