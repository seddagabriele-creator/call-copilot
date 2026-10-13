import Foundation
import Speech

struct LanguageOption: Identifiable, Equatable {
    let code: String
    let name: String
    var id: String { code }
}

/// Impostazioni dell'utente, salvate in UserDefaults.
enum Settings {
    private static let languageKey = "speechLanguage"
    private static let transcriptKey = "showTranscriptInOverlay"
    private static let userNameKey = "userName"

    /// Valore speciale: la lingua viene rilevata nei primi secondi di ascolto.
    /// Scelta consapevole per le riunioni in cui la lingua cambia: può aprire buchi.
    static let autoLanguageCode = "auto"

    /// Lingue di trascrizione. Ognuna richiede il modello della Dettatura scaricato
    /// sul Mac (Impostazioni di Sistema → Tastiera → Dettatura → Lingue).
    static let languages: [LanguageOption] = [
        LanguageOption(code: "it-IT", name: "Italiano"),
        LanguageOption(code: "en-US", name: "English"),
        LanguageOption(code: "es-ES", name: "Español"),
    ]

    /// Voci del menu Lingua: le lingue fisse, poi il rilevamento automatico.
    static var menuOptions: [LanguageOption] {
        languages + [LanguageOption(code: autoLanguageCode, name: "Automatica")]
    }

    /// Lingua fissa per tutta la chiamata. Il brief, se c'è, la sovrascrive per quella chiamata.
    static var languageCode: String {
        get { UserDefaults.standard.string(forKey: languageKey) ?? Config.defaultLanguageCode }
        set { UserDefaults.standard.set(newValue, forKey: languageKey) }
    }

    static var isAutomatic: Bool { languageCode == autoLanguageCode }

    /// Il codice con cui aprire il riconoscitore: quello chiesto se il suo modello è sul
    /// Mac, altrimenti una variante della stessa lingua che c'è (es. English (UK) al posto
    /// di English (US): la Dettatura di macOS scarica la variante che l'utente ha scelto).
    static func onDeviceCode(for code: String) -> String {
        let wanted = Locale(identifier: code)
        if SFSpeechRecognizer(locale: wanted)?.supportsOnDeviceRecognition == true {
            return code
        }
        guard let language = wanted.language.languageCode?.identifier else { return code }
        let sibling = SFSpeechRecognizer.supportedLocales()
            .filter { $0.language.languageCode?.identifier == language }
            .sorted { $0.identifier < $1.identifier }
            .first { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
        guard let sibling else { return code }
        Log.info("Modello \(code) assente: uso la variante \(sibling.identifier)")
        return sibling.identifier
    }

    /// Il nome nel menu; per una variante (es. en-GB) quello della lingua (English).
    static func languageName(for code: String) -> String {
        if let exact = menuOptions.first(where: { $0.code == code }) { return exact.name }
        let language = Locale(identifier: code).language.languageCode?.identifier
        if let language, let sibling = languages.first(where: { Locale(identifier: $0.code).language.languageCode?.identifier == language }) {
            return sibling.name
        }
        return code
    }

    /// Fase 1: le ultime battute sotto la scheda. Utile per verificare la trascrizione.
    static var showTranscriptInOverlay: Bool {
        get { UserDefaults.standard.object(forKey: transcriptKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: transcriptKey) }
    }

    /// Nome con cui Claude si rivolge all'utente nei prompt.
    static var userName: String {
        get {
            if let saved = UserDefaults.standard.string(forKey: userNameKey), !saved.isEmpty { return saved }
            let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
            return first.isEmpty ? "tu" : first
        }
        set { UserDefaults.standard.set(newValue, forKey: userNameKey) }
    }
}
