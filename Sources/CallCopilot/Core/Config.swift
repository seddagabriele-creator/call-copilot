import Foundation

/// Tutti i parametri regolabili dell'app. Nessun numero magico altrove.
enum Config {
    // Lingua ed etichette
    /// Lingua usata quando il rilevamento automatico non conclude nulla.
    static let defaultLanguageCode = "it-IT"

    // Rilevamento della lingua (modalità Automatica)
    /// La finestra di ascolto si chiude appena un riconoscitore arriva a tante parole…
    static let languageProbeWords = 12
    /// …o comunque dopo questo tempo dall'avvio.
    static let languageProbeMaxSeconds: TimeInterval = 15
    /// Attesa dei risultati finali dopo la chiusura della finestra.
    static let languageProbeCollectSeconds: TimeInterval = 3
    /// Parole minime perché un flusso possa decidere la lingua.
    static let languageProbeMinWords = 4
    /// Etichetta dell'altra parte nella trascrizione e nei messaggi a Claude.
    /// L'audio di sistema è un flusso solo: una persona o dieci, è sempre "LORO".
    static let otherSpeakerLabel = "LORO"

    // Turni
    /// Un turno finisce quando il testo riconosciuto non cambia per questo tempo.
    static let endOfTurnSilenceSeconds: TimeInterval = 1.2
    /// Sotto questo numero di parole un turno non genera eventi (fase 2).
    static let minWordsForEvent = 4

    // Eventi (fase 2)
    static let monologueSeconds: TimeInterval = 60
    static let monologueRepeatSeconds: TimeInterval = 40
    static let silenceSeconds: TimeInterval = 8
    static let quietStartSeconds: TimeInterval = 60
    static let endOfCallMicIdleSeconds: TimeInterval = 20

    // Riconoscimento vocale
    /// Una richiesta di riconoscimento più lunga di così viene chiusa alla prima pausa utile.
    static let recognitionRequestMaxSeconds: TimeInterval = 50
    /// La pausa minima in cui è lecito chiudere una richiesta troppo lunga.
    static let requestRotationPauseSeconds: TimeInterval = 1.0
    static let recognitionRetryDelaySeconds: TimeInterval = 0.5
    static let maxConsecutiveRecognitionErrors = 5

    // Audio di sistema
    static let systemAudioSampleRate = 48_000
    static let systemAudioChannels = 1

    // Overlay
    static let overlayWidth: CGFloat = 480
    static let overlayHeight: CGFloat = 64
    static let overlayTopInset: CGFloat = 8
    static let nudgeVisibleSeconds: TimeInterval = 12
    static let nudgeMinReplaceSeconds: TimeInterval = 8

    // Dati
    static var dataDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("CallCopilot", isDirectory: true)
    }
}
