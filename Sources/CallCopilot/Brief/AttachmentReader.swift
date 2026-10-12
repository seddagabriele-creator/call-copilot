import Foundation
import PDFKit

/// Testo degli allegati al brief: PDF con PDFKit, Word e simili con `textutil` di macOS.
enum AttachmentReader {
    static func text(of url: URL) -> String? {
        switch url.pathExtension.lowercased() {
        case "pdf":
            return PDFDocument(url: url)?.string
        case "txt", "md", "markdown", "csv":
            return try? String(contentsOf: url, encoding: .utf8)
        default:
            return textutil(url) ?? (try? String(contentsOf: url, encoding: .utf8))
        }
    }

    private static func textutil(_ url: URL) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/textutil")
        process.arguments = ["-convert", "txt", "-stdout", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
