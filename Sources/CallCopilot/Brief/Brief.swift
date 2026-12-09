import Foundation

enum BriefKind: String, CaseIterable, Identifiable {
    case colloquio, vendita, team, generico

    var id: String { rawValue }

    var title: String {
        switch self {
        case .colloquio: return "Colloquio di lavoro"
        case .vendita: return "Chiamata commerciale"
        case .team: return "Riunione interna"
        case .generico: return "Assistente generico"
        }
    }
}

/// Il brief della prossima chiamata: intestazione (tipo, lingua, titolo) + corpo in Markdown.
/// Salvato in ~/CallCopilot/briefs/, con una copia `current.md` che è quella in uso.
struct Brief {
    var kind: BriefKind
    var languageCode: String
    var title: String
    var body: String

    static var directory: URL {
        Config.dataDirectory.appendingPathComponent("briefs", isDirectory: true)
    }

    static var currentURL: URL {
        directory.appendingPathComponent("current.md")
    }

    static func loadCurrent() -> Brief? {
        guard let text = try? String(contentsOf: currentURL, encoding: .utf8) else { return nil }
        return parse(text)
    }

    static func clearCurrent() {
        try? FileManager.default.removeItem(at: currentURL)
    }

    static func parse(_ text: String) -> Brief? {
        var lines = text.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        lines.removeFirst()
        var header: [String: String] = [:]
        while let line = lines.first {
            lines.removeFirst()
            if line.trimmingCharacters(in: .whitespaces) == "---" { break }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            header[key] = value
        }
        guard let kind = BriefKind(rawValue: header["tipo"] ?? "") else { return nil }
        return Brief(
            kind: kind,
            languageCode: header["lingua"] ?? Config.defaultLanguageCode,
            title: cleanTitle(header["titolo"] ?? ""),
            body: lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    /// Titolo dal corpo: la prima riga non vuota, senza cancelletti e senza il "Brief:" iniziale.
    static func title(from body: String) -> String {
        let first = body.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        return cleanTitle(first)
    }

    /// Senza cancelletti, spazi e il "Brief:" iniziale (anche nei brief salvati prima di questa pulizia).
    static func cleanTitle(_ raw: String) -> String {
        var title = raw.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespaces))
        if title.lowercased().hasPrefix("brief:") {
            title = String(title.dropFirst("brief:".count)).trimmingCharacters(in: .whitespaces)
        }
        return title
    }

    func serialized() -> String {
        "---\ntipo: \(kind.rawValue)\nlingua: \(languageCode)\ntitolo: \(title)\n---\n\n\(body)\n"
    }

    /// Salva con data nel nome e come brief corrente.
    @discardableResult
    func save() throws -> URL {
        try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let url = Self.directory.appendingPathComponent("\(formatter.string(from: Date()))-\(kind.rawValue).md")
        let text = serialized()
        try text.write(to: url, atomically: true, encoding: .utf8)
        try text.write(to: Self.currentURL, atomically: true, encoding: .utf8)
        return url
    }
}
