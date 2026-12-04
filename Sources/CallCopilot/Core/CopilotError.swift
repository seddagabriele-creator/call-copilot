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
    case microphoneStartFailed(String)

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            return "Manca il permesso Microfono: Impostazioni di Sistema → Privacy e sicurezza → Microfono."
        case .speechDenied:
            return "Manca il permesso Riconoscimento vocale: Impostazioni di Sistema → Privacy e sicurezza → Riconoscimento vocale."
        case .screenCaptureDenied:
            return "Registrazione schermo negata da macOS (serve per l'audio di sistema). Nella finestra di macOS scegli Apri Impostazioni di Sistema, abilita CallCopilot, poi Esci e riapri. Se l'hai appena abilitata, basta Esci e riapri."
        case .localeUnavailable(let language):
            return "Riconoscimento vocale non disponibile per \(language) su questo Mac."
        case .onDeviceUnavailable(let language):
            return "Modello \(language) non scaricato: Impostazioni di Sistema → Accessibilità → Controllo vocale, attivalo, scegli \(language) in Lingua e aspetta la fine del download; poi Esci e riapri l'app."
        case .noDisplay:
            return "Nessuno schermo da cui catturare l'audio di sistema."
        case .noMicrophone:
            return "Nessun microfono disponibile."
        case .microphoneStartFailed(let detail):
            return "Il microfono non parte (\(detail)). Se usi cuffie Bluetooth, aspetta che siano collegate e premi Riprova; altrimenti controlla Impostazioni di Sistema → Suono → Ingresso."
        }
    }
}
