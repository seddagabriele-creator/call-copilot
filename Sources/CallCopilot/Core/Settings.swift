import Foundation

/// Impostazioni dell'utente, salvate in UserDefaults.
enum Settings {
    private static let languageKey = "speechLanguage"

    /// Lingue di trascrizione. Ognuna richiede il modello della Dettatura scaricato
    /// sul Mac (Impostazioni di Sistema → Tastiera → Dettatura → Lingue).
    static let languages: [(code: String, name: String)] = [
        ("it-IT", "Italiano"),
        ("en-US", "English"),
        ("es-ES", "Español"),
    ]

    static var languageCode: String {
        get { UserDefaults.standard.string(forKey: languageKey) ?? Config.defaultLanguageCode }
        set { UserDefaults.standard.set(newValue, forKey: languageKey) }
    }

    static var locale: Locale { Locale(identifier: languageCode) }

    static func languageName(for code: String) -> String {
        languages.first { $0.code == code }?.name ?? code
    }
}
