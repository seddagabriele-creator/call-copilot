import Foundation

/// Errori che l'utente deve leggere: ognuno dice cosa fare.
enum CopilotError: LocalizedError {
    case microphoneDenied
    case speechDenied
    case screenCaptureDenied
    case localeUnavailable(language: String)
    case onDeviceUnavailable(language: String)
    case noDisplay
    case noMicrophone

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            return "Manca il permesso Microfono: Impostazioni di Sistema → Privacy e sicurezza → Microfono."
        case .speechDenied:
            return "Manca il permesso Riconoscimento vocale: Impostazioni di Sistema → Privacy e sicurezza → Riconoscimento vocale."
        case .screenCaptureDenied:
            return "Per l'audio di sistema serve Registrazione schermo: abilita Call Copilot in Impostazioni di Sistema → Privacy e sicurezza → Registrazione schermo, poi Esci e riapri l'app. Se risulta già abilitato, toglilo con – e riabilitalo: dopo un aggiornamento macOS lo considera un'app nuova."
        case .localeUnavailable(let language):
            return "Riconoscimento vocale non disponibile per \(language) su questo Mac."
        case .onDeviceUnavailable(let language):
            return "Modello \(language) non scaricato: Impostazioni di Sistema → Tastiera → Dettatura → Lingue, aggiungi \(language), poi Riprova."
        case .noDisplay:
            return "Nessuno schermo da cui catturare l'audio di sistema."
        case .noMicrophone:
            return "Nessun microfono disponibile."
        }
    }
}
