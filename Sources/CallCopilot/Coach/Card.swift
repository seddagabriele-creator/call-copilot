import Foundation

/// Quello che l'utente vede sopra la webcam: da due a cinque frasi da dire così come
/// sono, più al massimo una frase di apertura o chiusura.
struct Card: Equatable {
    enum Kind: String {
        case ricorda, cambia, frase, attenzione, chiedi
    }

    /// Una riga della scheda. Se il modello la segna con "~" all'inizio, non viene dal
    /// brief: sta improvvisando, e la riga si vede in un altro stile.
    struct Line: Equatable {
        let text: String
        let improvised: Bool

        init(text: String, improvised: Bool) {
            self.text = text
            self.improvised = improvised
        }

        /// Dal testo del modello: toglie il segno "~", pulisce, tronca a `maxWords`.
        /// I `**grassetti**` restano nel testo: li rende la scheda.
        init(raw: String, maxWords: Int) {
            var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            var improvised = false
            while text.hasPrefix("~") {
                improvised = true
                text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            self.init(text: clipWords(text, to: maxWords), improvised: improvised)
        }

        /// Con il segno, per il log e per dire al modello cosa c'è a schermo.
        var marked: String { improvised ? "~ \(text)" : text }
    }

    let kind: Kind
    /// Il succo dell'ultimo intervento dell'altra parte (la domanda, o i punti toccati):
    /// resta sopra le frasi, con l'etichetta LORO, così si vede cosa è stato chiesto.
    let ask: [String]
    let points: [Line]
    let phrase: Line?
    let reason: String
    let done: [String]

    var priority: Int {
        switch kind {
        case .attenzione: return 5
        case .ricorda: return 4
        case .chiedi: return 3
        case .cambia: return 2
        case .frase: return 1
        }
    }

    var title: String {
        switch kind {
        case .ricorda: return "Ricorda"
        case .cambia: return "Cambia tema"
        case .frase: return "Frase"
        case .attenzione: return "Attenzione"
        case .chiedi: return "Chiedi"
        }
    }

    /// Solo le frasi da dire: è su queste che si evita di ripetere una scheda.
    var text: String { (points.map(\.marked) + [phrase?.marked ?? ""]).joined(separator: " | ") }
    /// Tutta la scheda, per il log e per dire al modello cosa c'è a schermo.
    var summary: String { ask.isEmpty ? "io: \(text)" : "loro: \(ask.joined(separator: " / ")) — io: \(text)" }
    var isEmpty: Bool { points.isEmpty && (phrase?.text.isEmpty ?? true) }
}

/// Risposta del modello: una scheda, niente (`none`) o "togli la scheda" (`clear`).
enum CoachReply {
    case card(Card)
    case none(reason: String, done: [String])
    case clear(done: [String])

    static func parse(_ raw: String) -> CoachReply? {
        guard let json = extractJSON(raw),
              let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { return nil }
        let type = (object["type"] as? String ?? "none").lowercased()
        let done = object["done"] as? [String] ?? []
        let reason = object["reason"] as? String ?? ""
        switch type {
        case "none":
            return .none(reason: reason, done: done)
        case "clear":
            return .clear(done: done)
        default:
            guard let kind = Card.Kind(rawValue: type == "manca" ? "ricorda" : type) else { return nil }
            var points = (object["points"] as? [String] ?? [])
                .map { Card.Line(raw: $0, maxWords: Config.maxPointWords) }
                .filter { !$0.text.isEmpty }
            if points.count > Config.maxCardPoints {
                points = Array(points.prefix(Config.maxCardPoints))
            }
            var phrase = (object["phrase"] as? String).map { Card.Line(raw: $0, maxWords: Config.maxPhraseWords) }
            if phrase?.text.isEmpty == true { phrase = nil }
            // Formato vecchio: un solo testo.
            if points.isEmpty, phrase == nil, let text = object["text"] as? String {
                points = [Card.Line(raw: text, maxWords: Config.maxPointWords)].filter { !$0.text.isEmpty }
            }
            let ask = (object["ask"] as? [String] ?? [])
                .map { clipWords($0, to: Config.maxAskWords) }
                .filter { !$0.isEmpty }
                .prefix(Config.maxAskLines)
            let card = Card(kind: kind, ask: Array(ask), points: points, phrase: phrase, reason: reason, done: done)
            return card.isEmpty ? .none(reason: reason, done: done) : .card(card)
        }
    }

    private static func extractJSON(_ raw: String) -> Data? {
        guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}"), start < end else { return nil }
        return String(raw[start...end]).data(using: .utf8)
    }
}

/// Taglia solo testi assurdamente lunghi, e solo a fine frase: una riga che finisce
/// con "…" a metà pensiero fa più danno di una riga lunga.
private func clipWords(_ text: String, to words: Int) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = trimmed.split { $0.isWhitespace }
    guard parts.count > words else { return trimmed }
    let head = parts.prefix(words).map(String.init)
    if let last = head.lastIndex(where: { $0.hasSuffix(".") || $0.hasSuffix("?") || $0.hasSuffix("!") }), last > words / 3 {
        return head[...last].joined(separator: " ")
    }
    return trimmed
}
