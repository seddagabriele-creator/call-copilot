import Foundation

/// Errori che l'utente deve leggere: ognuno dice cosa fare.
enum CopilotError: LocalizedError {
    case microphoneDenied
    case speechDenied
    case screenCaptureDenied
    case localeUnavailable
    case onDeviceUnavailable
    case noDisplay
    case noMicrophone

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            return "Manca il permesso Microfono: Impostazioni di Sistema → Privacy e sicurezza → Microfono."
        case .speechDenied:
            return "Manca il permesso Riconoscimento vocale: Impostazioni di Sistema → Privacy e sicurezza → Riconoscimento vocale."
        case .screenCaptureDenied:
            return "Per l'audio di sistema serve Registrazione schermo: abilita Call Copilot in Impostazioni di Sistema → Privacy e sicurezza → Registrazione schermo, poi riavvia l'app."
        case .localeUnavailable:
            return "Riconoscimento vocale non disponibile per l'italiano su questo Mac."
        case .onDeviceUnavailable:
            return "Trascrizione locale in italiano non disponibile: Impostazioni di Sistema → Tastiera → Dettatura, attivala e aggiungi Italiano."
        case .noDisplay:
            return "Nessuno schermo da cui catturare l'audio di sistema."
        case .noMicrophone:
            return "Nessun microfono disponibile."
        }
    }
}
