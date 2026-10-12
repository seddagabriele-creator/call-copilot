import Foundation

/// Impostazioni dell'utente, salvate in UserDefaults.
enum Settings {
    private static let languageKey = "speechLanguage"

    /// Valore speciale: la lingua viene rilevata nei primi secondi di ascolto.
    static let autoLanguageCode = "auto"

    /// Lingue di trascrizione. Ognuna richiede il modello della Dettatura scaricato
    /// sul Mac (Impostazioni di Sistema → Tastiera → Dettatura → Lingue).
    static let languages: [(code: String, name: String)] = [
        ("it-IT", "Italiano"),
        ("en-US", "English"),
        ("es-ES", "Español"),
    ]

    /// Voci del menu Lingua: automatica più le lingue fisse.
    static var menuOptions: [(code: String, name: String)] {
        [(code: autoLanguageCode, name: "Automatica")] + languages
    }

    static var languageCode: String {
        get { UserDefaults.standard.string(forKey: languageKey) ?? autoLanguageCode }
        set { UserDefaults.standard.set(newValue, forKey: languageKey) }
    }

    static var isAutomatic: Bool { languageCode == autoLanguageCode }

    static func languageName(for code: String) -> String {
        menuOptions.first { $0.code == code }?.name ?? code
    }
}
