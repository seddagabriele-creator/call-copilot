import Foundation

/// Trascrizione della chiamata in corso: in memoria e su file, una riga per turno.
final class TranscriptStore {
    let fileURL: URL
    private(set) var utterances: [Utterance] = []

    private let queue = DispatchQueue(label: "it.callcopilot.transcript")
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    init(startedAt: Date = Date()) throws {
        let directory = Config.dataDirectory.appendingPathComponent("transcripts", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let nameFormatter = DateFormatter()
        nameFormatter.dateFormat = "yyyy-MM-dd-HHmm"
        let stamp = nameFormatter.string(from: startedAt)
        fileURL = directory.appendingPathComponent("\(stamp).md")
        try "# Trascrizione \(stamp)\n\n".write(to: fileURL, atomically: true, encoding: .utf8)
    }

    func append(_ utterance: Utterance) {
        queue.async {
            self.utterances.append(utterance)
            let line = "[\(self.timeFormatter.string(from: utterance.start))] \(utterance.speaker.label): \(utterance.text)\n"
            guard let data = line.data(using: .utf8),
                  let handle = try? FileHandle(forWritingTo: self.fileURL) else { return }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }
}
