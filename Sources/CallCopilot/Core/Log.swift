import Foundation
import os

/// Log su stdout, su os_log e in ~/CallCopilot/logs/app.log.
enum Log {
    /// Falso nel processo riconoscitore, dove stdout porta i risultati.
    static var printsToStdout = true
    /// Etichetta per distinguere i processi nel file di log (es. "helper").
    static var tag = ""

    private static let logger = Logger(subsystem: "it.callcopilot", category: "app")
    private static let queue = DispatchQueue(label: "it.callcopilot.log")
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()
    private static let fileURL: URL? = {
        let directory = Config.dataDirectory.appendingPathComponent("logs", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        return directory.appendingPathComponent("app.log")
    }()

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        write(level: "info", message)
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        write(level: "error", message)
    }

    private static func write(level: String, _ message: String) {
        let label = tag.isEmpty ? "" : " [\(tag)]"
        let line = "\(timeFormatter.string(from: Date())) [\(level)]\(label) \(message)\n"
        if printsToStdout {
            print(line, terminator: "")
        }
        guard let fileURL, let data = line.data(using: .utf8) else { return }
        queue.async {
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: fileURL)
            }
        }
    }
}
