import Foundation

/// Il dopo-chiamata: brief, trascrizione, schede mostrate e il giudizio di Claude.
/// Salvato in ~/CallCopilot/debriefs/<data>.md, accanto alla trascrizione.
struct Debrief {
    let startedAt: Date
    let endedAt: Date
    let brief: Brief?
    let transcript: String
    let transcriptURL: URL
    let cards: [String]
    let text: String
    let fileURL: URL

    static var directory: URL {
        Config.dataDirectory.appendingPathComponent("debriefs", isDirectory: true)
    }

    var title: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "d MMM yyyy, HH:mm"
        let when = formatter.string(from: startedAt)
        if let brief {
            return "\(brief.title.isEmpty ? brief.kind.title : brief.title) · \(when)"
        }
        return "Chiamata del \(when)"
    }

    var durationMinutes: Int {
        max(1, Int(endedAt.timeIntervalSince(startedAt) / 60))
    }

    /// Tutto il materiale, nell'ordine in cui Claude lo deve leggere: per la chat e per claude.ai.
    var materials: String {
        var parts: [String] = []
        if let brief {
            parts.append("# Brief della chiamata (\(brief.kind.title), \(Settings.languageName(for: brief.languageCode)))\n\n\(brief.body)")
        } else {
            parts.append("# Brief\n\nNessun brief: la chiamata è stata solo trascritta.")
        }
        parts.append("# Trascrizione (IO = \(Settings.userName), LORO = l'altra parte)\n\n\(transcript)")
        parts.append("# Schede mostrate durante la chiamata\n\n" + (cards.isEmpty ? "Nessuna." : cards.joined(separator: "\n")))
        parts.append("# Debrief\n\n\(text)")
        return parts.joined(separator: "\n\n")
    }

    /// Il messaggio che compare già scritto su claude.ai; il materiale arriva come file.
    static let claudeOpening = "Sei il mio coach per le chiamate di lavoro. Qui sotto incollo il brief che avevo preparato, la trascrizione completa della chiamata (IO sono io, LORO l'altra parte), le schede che il mio assistente mi ha mostrato in diretta e il debrief già scritto. Voglio ragionare con te su come è andata: rispondi diretto, cita le battute, non lisciarmi il pelo e non infierire. Comincia chiedendomi cosa voglio approfondire.\n\n"

    /// Tutto in un file, da trascinare nella chat.
    var materialsFileURL: URL {
        fileURL.deletingPathExtension().appendingPathExtension("per-claude.md")
    }

    func writeMaterialsFile() throws {
        try ("# Chiamata: \(title)\n\n" + materials + "\n").write(to: materialsFileURL, atomically: true, encoding: .utf8)
    }

    /// Per ritrovare l'ultimo debrief dopo un riavvio: tutto quello che serve, in JSON.
    struct Record: Codable {
        var startedAt: Date
        var endedAt: Date
        var briefKind: String?
        var briefLanguage: String?
        var briefTitle: String?
        var briefBody: String?
        var transcript: String
        var transcriptPath: String
        var cards: [String]
        var text: String
        var filePath: String
    }

    var record: Record {
        Record(startedAt: startedAt, endedAt: endedAt, briefKind: brief?.kind.rawValue, briefLanguage: brief?.languageCode,
               briefTitle: brief?.title, briefBody: brief?.body, transcript: transcript, transcriptPath: transcriptURL.path,
               cards: cards, text: text, filePath: fileURL.path)
    }

    init(record: Record) {
        startedAt = record.startedAt
        endedAt = record.endedAt
        if let kind = record.briefKind.flatMap(BriefKind.init(rawValue:)), let body = record.briefBody {
            brief = Brief(kind: kind, languageCode: record.briefLanguage ?? Config.defaultLanguageCode, title: record.briefTitle ?? "", body: body)
        } else {
            brief = nil
        }
        transcript = record.transcript
        transcriptURL = URL(fileURLWithPath: record.transcriptPath)
        cards = record.cards
        text = record.text
        fileURL = URL(fileURLWithPath: record.filePath)
    }

    init(startedAt: Date, endedAt: Date, brief: Brief?, transcript: String, transcriptURL: URL, cards: [String], text: String, fileURL: URL) {
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.brief = brief
        self.transcript = transcript
        self.transcriptURL = transcriptURL
        self.cards = cards
        self.text = text
        self.fileURL = fileURL
    }

    var recordURL: URL { fileURL.deletingPathExtension().appendingPathExtension("json") }

    func saveRecord() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(record).write(to: recordURL)
    }

    /// L'ultimo debrief scritto, se c'è, anche di una sessione precedente.
    static func loadLatest() -> Debrief? {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return nil }
        let records = files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        for url in records {
            if let data = try? Data(contentsOf: url), let record = try? decoder.decode(Record.self, from: data) {
                return Debrief(record: record)
            }
        }
        return nil
    }
}

/// Scrive il debrief con Opus e prompts/debrief.md, a fine chiamata.
enum DebriefBuilder {
    /// Vale la pena solo per una chiamata vera: abbastanza lunga, con l'altra parte che ha parlato.
    static func isWorthIt(store: TranscriptStore, startedAt: Date) -> Bool {
        let seconds = Date().timeIntervalSince(startedAt)
        let utterances = store.snapshot()
        let theirs = utterances.filter { $0.speaker == .them }.count
        return seconds >= Config.debriefMinSeconds && utterances.count >= Config.debriefMinUtterances && theirs > 0
    }

    /// Con il brief, il debrief giudica la chiamata contro quello che era stato preparato.
    /// Senza, è un resoconto: cosa è stato detto e deciso, cosa resta da fare, e il
    /// feedback solo se la trascrizione da sola mostra qualcosa di concreto.
    static func build(brief: Brief?, store: TranscriptStore, cards: [String], startedAt: Date) async throws -> Debrief {
        guard let prompt = Resources.prompt(brief == nil ? "resoconto" : "debrief") else {
            throw ClaudeError.failed("prompt del debrief non trovato nell'app")
        }
        let name = Settings.userName
        let system = prompt.replacingOccurrences(of: "{{NOME}}", with: name)
        let transcript = store.text()

        var input = ""
        if let brief {
            input += "# Brief della chiamata (\(brief.kind.title), \(Settings.languageName(for: brief.languageCode)))\n\n\(brief.body)\n\n"
        }
        input += "# Trascrizione (IO = \(name), LORO = l'altra parte)\n\n\(transcript)\n"
        if brief != nil {
            input += "\n# Schede mostrate a \(name) durante la chiamata\n\n" + (cards.isEmpty ? "Nessuna." : cards.joined(separator: "\n")) + "\n"
        }

        let text = try await ClaudeOneShot.run(
            systemPrompt: system,
            prompt: input,
            model: Config.claudeBriefModel,
            timeout: Config.claudeDebriefTimeoutSeconds
        )
        let endedAt = Date()

        try FileManager.default.createDirectory(at: Debrief.directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let stamp = formatter.string(from: startedAt)
        let fileURL = Debrief.directory.appendingPathComponent("\(stamp).md")
        let header = "# Debrief \(stamp)\n\nBrief: \(brief?.title ?? "nessuno")\nTrascrizione: \(store.fileURL.lastPathComponent)\n\n"
        try (header + text + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
        Log.info("Debrief salvato: \(fileURL.path)")

        let debrief = Debrief(
            startedAt: startedAt, endedAt: endedAt, brief: brief, transcript: transcript,
            transcriptURL: store.fileURL, cards: cards, text: text, fileURL: fileURL
        )
        try? debrief.saveRecord()
        return debrief
    }
}
