/// Chi sta parlando. Il microfono è sempre "io", l'audio di sistema è sempre l'altro.
enum Speaker: String {
    case me
    case them

    /// Etichetta nella trascrizione e nei messaggi a Claude (vedi prompts/live.md).
    var label: String {
        switch self {
        case .me: return "IO"
        case .them: return Config.otherSpeakerLabel
        }
    }
}
