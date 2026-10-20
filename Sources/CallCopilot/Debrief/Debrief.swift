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

    /// Da incollare su claude.ai per continuare a ragionare sulla chiamata.
    var promptForClaude: String {
        """
        Sei il mio coach per le chiamate di lavoro. Qui sotto trovi il brief che avevo preparato, la trascrizione completa della chiamata (IO sono io, LORO l'altra parte), le schede che il mio assistente mi ha mostrato in diretta e il debrief già scritto. Voglio ragionare con te su come è andata: rispondi diretto, cita le battute, non lisciarmi il pelo e non infierire. Comincia chiedendomi cosa voglio approfondire.

        \(materials)
        """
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

    static func build(brief: Brief?, store: TranscriptStore, cards: [String], startedAt: Date) async throws -> Debrief {
        guard let prompt = Resources.prompt("debrief") else {
            throw ClaudeError.failed("prompt del debrief non trovato nell'app")
        }
        let name = Settings.userName
        let system = prompt.replacingOccurrences(of: "{{NOME}}", with: name)
        let transcript = store.text()

        var input = ""
        if let brief {
            input += "# Brief della chiamata (\(brief.kind.title), \(Settings.languageName(for: brief.languageCode)))\n\n\(brief.body)\n\n"
        } else {
            input += "# Brief\n\nNessun brief: la chiamata è stata solo trascritta. Salta i punti che dipendono dal brief.\n\n"
        }
        input += "# Trascrizione (IO = \(name), LORO = l'altra parte)\n\n\(transcript)\n\n"
        input += "# Schede mostrate a \(name) durante la chiamata\n\n" + (cards.isEmpty ? "Nessuna." : cards.joined(separator: "\n")) + "\n"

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

        return Debrief(
            startedAt: startedAt, endedAt: endedAt, brief: brief, transcript: transcript,
            transcriptURL: store.fileURL, cards: cards, text: text, fileURL: fileURL
        )
    }
}
