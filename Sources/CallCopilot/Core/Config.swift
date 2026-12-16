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
    /// Confidenza media degli ultimi turni sotto la quale la lingua viene rilevata di nuovo…
    static let languageRedetectConfidence = 0.4
    /// …calcolata su questi turni di fila…
    static let languageRedetectTurns = 3
    /// …e mai più spesso di così sullo stesso flusso.
    static let languageRedetectCooldownSeconds: TimeInterval = 60
    /// Etichetta dell'altra parte nella trascrizione e nei messaggi a Claude.
    /// L'audio di sistema è un flusso solo: una persona o dieci, è sempre "LORO".
    static let otherSpeakerLabel = "LORO"

    // Turni
    /// Un turno finisce quando il testo riconosciuto non cambia per questo tempo.
    static let endOfTurnSilenceSeconds: TimeInterval = 1.2
    /// Sotto questo numero di parole un turno non genera eventi (fase 2).
    static let minWordsForEvent = 4

    // Eventi (fase 2)
    static let silenceSeconds: TimeInterval = 8
    static let quietStartSeconds: TimeInterval = 60
    static let endOfCallMicIdleSeconds: TimeInterval = 20

    // Riconoscimento vocale
    /// Una richiesta di riconoscimento più lunga di così viene chiusa alla prima pausa utile.
    static let recognitionRequestMaxSeconds: TimeInterval = 50
    /// Oltre questo, la richiesta si chiude anche se si sta ancora parlando: una
    /// richiesta troppo lunga smette di produrre testo e si perdono minuti interi.
    static let recognitionRequestHardMaxSeconds: TimeInterval = 60
    /// La pausa minima in cui è lecito chiudere una richiesta troppo lunga.
    static let requestRotationPauseSeconds: TimeInterval = 1.0
    static let recognitionRetryDelaySeconds: TimeInterval = 0.5
    static let maxConsecutiveRecognitionErrors = 5
    /// Errori più distanti di così non si sommano: nei silenzi lunghi qualche errore è normale.
    static let recognitionErrorWindowSeconds: TimeInterval = 30

    // Microfono e audio di sistema
    /// Microfono senza buffer per più di tanto = motore morto: si riavvia.
    static let micWatchdogSeconds: TimeInterval = 10
    /// Il motore audio a volte non parte al primo colpo (cuffie Bluetooth che si
    /// collegano, dispositivo occupato): tentativi e pausa tra uno e l'altro. Dal
    /// terzo tentativo in poi si rinuncia alla cancellazione dell'eco.
    static let micStartAttempts = 4
    static let micStartRetrySeconds: TimeInterval = 0.8
    static let systemAudioSampleRate = 48_000
    static let systemAudioChannels = 1
    /// Audio di sistema senza campioni per più di tanto = flusso morto: si riavvia.
    static let systemAudioWatchdogSeconds: TimeInterval = 10
    /// Ripartenze di fila per mancanza di campioni; poi si aspetta che tornino da soli.
    static let systemAudioMaxIdleRestarts = 3
    /// Dopo un cambio di schermi (monitor, risveglio) si aspetta che si assestino…
    static let systemAudioScreenChangeSettleSeconds: TimeInterval = 2
    /// …e il flusso si considera vivo se l'ultimo campione è più recente di così.
    static let systemAudioFlowingSeconds: TimeInterval = 3
    /// Ripartenza: la prima attesa tra due tentativi, che raddoppia fino al massimo.
    /// Si riprova finché l'ascolto è attivo.
    static let systemAudioRestartFirstDelaySeconds: TimeInterval = 0.5
    static let systemAudioRestartMaxDelaySeconds: TimeInterval = 10
    /// Dopo tanti tentativi falliti compare l'avviso nel menu…
    static let systemAudioRestartWarnAfterAttempts = 4
    /// …e nel log finisce un tentativo ogni tanti.
    static let systemAudioRestartLogEveryAttempts = 10

    // Microfono
    /// Cancellazione dell'eco di Apple (voice processing): senza cuffie toglie
    /// dal microfono l'audio che esce dalle casse, così la riga IO resta pulita.
    static let micEchoCancellation = true

    // Overlay
    static let overlayWidth: CGFloat = 480
    static let overlayHeight: CGFloat = 64
    static let overlayTopInset: CGFloat = 8
    /// Ogni quanto la scheda controlla se il mouse le sta sopra. I click la attraversano,
    /// quindi la finestra non riceve eventi del mouse: la posizione va letta a intervalli.
    static let overlayMousePollSeconds: TimeInterval = 0.1

    // Coach (fase 2)
    /// Modelli di Claude Code: alias, così seguono l'abbonamento.
    static let claudeLiveModel = "sonnet"
    static let claudeBriefModel = "opus"
    /// In diretta una risposta arriva in pochi secondi: oltre questo è persa, si riprova.
    static let claudeTurnTimeoutSeconds: TimeInterval = 20
    /// Dopo tanti errori di fila la sessione Claude Code si riapre da capo…
    static let coachRestartAfterFailures = 2
    /// …non più di tante volte per chiamata.
    static let coachMaxRestarts = 5
    /// Le ultime battute che una sessione riaperta rilegge per riprendere il filo.
    static let coachRecapLines = 60
    static let claudeBriefTimeoutSeconds: TimeInterval = 240
    /// Ogni quanto il coach controlla i silenzi.
    static let coachTickSeconds: TimeInterval = 5
    /// Quando l'utente finisce un turno il coach rilegge quello che ha detto, per correggere
    /// o frenare (evento `fine_turno_io`). Una risposta lunga si spezza in molti turni:
    /// non più di una rilettura in questo intervallo.
    static let meTurnMinIntervalSeconds: TimeInterval = 15
    /// Quante schede già mostrate Claude rivede a ogni evento, per non ripetersi.
    static let shownCardsInContext = 8
    /// Una scheda resta finché il coach non la toglie o la sostituisce; questo è solo
    /// il limite di sicurezza, se Claude non risponde più: conta dall'ultima risposta.
    static let cardMaxVisibleSeconds: TimeInterval = 240
    /// Una scheda identica a una già mostrata entro questo tempo viene scartata.
    static let cardDedupSeconds: TimeInterval = 300
    /// Pensieri interi, da dire così come sono: fino a quattro. Il limite di parole è
    /// solo di sicurezza e taglia a fine frase, mai a metà: una riga troncata con "…"
    /// lascia l'utente bloccato esattamente lì.
    static let maxCardPoints = 4
    static let maxPointWords = 70
    static let maxPhraseWords = 50
    /// Il succo dell'ultimo intervento dell'altra parte, sopra le frasi: fino a 3 righe corte.
    static let maxAskLines = 3
    static let maxAskWords = 14

    // Aiuto
    /// Istruzioni sul sito, aperte dal menu quando c'è un avviso.
    static let helpURL = URL(string: "https://call-copilot-ten.vercel.app/#faq-screen-recording")!

    // Debrief (fase 3)
    /// Sotto questa durata, o senza turni dell'altra parte, niente debrief.
    static let debriefMinSeconds: TimeInterval = 120
    static let debriefMinUtterances = 6
    static let claudeDebriefTimeoutSeconds: TimeInterval = 300
    /// Risposte della chat sul debrief (Opus): più lente del coach in diretta.
    static let claudeChatTimeoutSeconds: TimeInterval = 120

    // Condivisione schermo: finestre che le app di chiamata mostrano mentre condividono.
    /// Proprietario (minuscolo, contenuto nel nome dell'app) e pezzi di titolo (minuscoli).
    struct ScreenShareSignal {
        let owner: String
        let names: [String]
    }
    static let screenShareCheckSeconds: TimeInterval = 2
    static let screenShareSignals: [ScreenShareSignal] = [
        ScreenShareSignal(owner: "zoom", names: ["share toolbar", "share statusbar", "sharing"]),
        ScreenShareSignal(owner: "chrome", names: ["is sharing your screen", "is sharing a window", "condividendo lo schermo", "condividendo una finestra", "compartiendo", "sharing your screen"]),
        ScreenShareSignal(owner: "brave", names: ["is sharing your screen", "condividendo lo schermo", "sharing your screen"]),
        ScreenShareSignal(owner: "edge", names: ["is sharing your screen", "condividendo lo schermo", "sharing your screen"]),
        ScreenShareSignal(owner: "arc", names: ["is sharing your screen", "condividendo lo schermo", "sharing your screen"]),
        ScreenShareSignal(owner: "slack", names: ["sharing your screen", "condividendo lo schermo", "stai condividendo", "you're sharing"]),
        ScreenShareSignal(owner: "teams", names: ["sharing", "condivisione", "condividendo"]),
        ScreenShareSignal(owner: "webex", names: ["sharing", "condivisione"]),
    ]

    // Dati
    static var dataDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("CallCopilot", isDirectory: true)
    }
}
