import Foundation

/// Quello che l'utente vede sopra la webcam: da due a cinque frasi da dire così come
/// sono, più al massimo una frase di apertura o chiusura.
struct Card: Equatable {
    enum Kind: String {
        case ricorda, cambia, frase, attenzione, chiedi
    }

    let kind: Kind
    let points: [String]
    let phrase: String?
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

    var text: String { (points + [phrase ?? ""]).joined(separator: " | ") }
    var isEmpty: Bool { points.isEmpty && (phrase ?? "").isEmpty }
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
                .map { clip($0, words: Config.maxPointWords) }
                .filter { !$0.isEmpty }
            if points.count > Config.maxCardPoints {
                points = Array(points.prefix(Config.maxCardPoints))
            }
            var phrase = (object["phrase"] as? String).map { clip($0, words: Config.maxPhraseWords) }
            if phrase?.isEmpty == true { phrase = nil }
            // Formato vecchio: un solo testo.
            if points.isEmpty, phrase == nil, let text = object["text"] as? String {
                points = [clip(text, words: Config.maxPointWords)]
            }
            let card = Card(kind: kind, points: points, phrase: phrase, reason: reason, done: done)
            return card.isEmpty ? .none(reason: reason, done: done) : .card(card)
        }
    }

    private static func extractJSON(_ raw: String) -> Data? {
        guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}"), start < end else { return nil }
        return String(raw[start...end]).data(using: .utf8)
    }

    private static func clip(_ text: String, words: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split { $0.isWhitespace }
        guard parts.count > words else { return trimmed }
        return parts.prefix(words).joined(separator: " ") + "…"
    }
}
