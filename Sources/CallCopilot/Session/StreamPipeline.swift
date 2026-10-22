import AVFoundation
import Foundation

/// Un flusso audio → trascrizione → turni, tutto su una coda seriale.
/// In modalità automatica parte con una sonda che ascolta in tutte le lingue;
/// la sessione decide la lingua di questo flusso e chiama `activate`. Se poi il
/// riconoscitore resta incerto per troppi turni, la sonda riparte.
final class StreamPipeline {
    enum LanguageMode {
        case fixed(code: String, name: String)
        case detect([LanguageProbe.Candidate])
    }

    let speaker: Speaker
    var onPartial: ((Speaker, String) -> Void)?
    var onUtterance: ((Utterance) -> Void)?
    var onLanguageScores: ((Speaker, [LanguageProbe.Score]) -> Void)?
    /// La trascrizione di questo flusso si è fermata da sola, con il motivo.
    var onFailure: ((Speaker, String) -> Void)?

    private let queue: DispatchQueue
    private let source: AudioSource
    private let detector: TurnDetector
    /// Lingue tra cui scegliere in modalità automatica; nil se la lingua è fissa.
    private let candidates: [LanguageProbe.Candidate]?
    private var transcriber: SpeechTranscribing?
    private var probe: LanguageProbe?
    private var loggedFirstText = false
    private var recentConfidences: [Double] = []
    private var lastActivation = Date.distantPast

    init(speaker: Speaker, source: AudioSource, language: LanguageMode) throws {
        self.speaker = speaker
        self.source = source
        queue = DispatchQueue(label: "it.callcopilot.stream.\(speaker.rawValue)")
        detector = TurnDetector(speaker: speaker, queue: queue)

        switch language {
        case .fixed(let code, let name):
            candidates = nil
            let transcriber = try makeTranscriber(code: code, name: name)
            wire(transcriber)
            self.transcriber = transcriber
        case .detect(let list):
            candidates = list
        }

        source.onBuffer = { [weak self] buffer in
            guard let self else { return }
            self.queue.async {
                if let transcriber = self.transcriber {
                    transcriber.append(buffer)
                    self.rotateRequestIfStale(transcriber)
                } else {
                    self.probe?.append(buffer)
                }
            }
        }
        if let mic = source as? MicCapture {
            // Dispositivo cambiato: il formato dell'audio può essere diverso, la
            // richiesta in corso si chiude e se ne apre una nuova con il formato nuovo.
            mic.onRestart = { [weak self] in
                guard let self else { return }
                self.queue.async {
                    if self.detector.hasOpenTurn {
                        self.detector.finishTurn() // → onUtterance → restart
                    } else {
                        self.transcriber?.restart()
                    }
                }
            }
        }
        detector.onPartial = { [weak self] text in
            guard let self else { return }
            self.onPartial?(self.speaker, text)
        }
        detector.onUtterance = { [weak self] utterance in
            guard let self else { return }
            self.onUtterance?(utterance)
            // Ogni turno chiuso apre una richiesta nuova: testi puliti, richieste corte.
            self.transcriber?.restart()
        }
    }

    func start() async throws {
        queue.sync {
            if let transcriber {
                transcriber.start()
            } else {
                startProbe()
            }
        }
        try await source.start()
    }

    /// Fissa la lingua e avvia la trascrizione vera. Le parole già sentite dalla
    /// sonda in quella lingua diventano il primo turno.
    func activate(code: String, name: String) throws {
        try queue.sync {
            guard transcriber == nil else { return }
            let heard = probe?.text(for: code) ?? ""
            probe?.cancel()
            probe = nil
            let transcriber = try makeTranscriber(code: code, name: name)
            wire(transcriber)
            self.transcriber = transcriber
            transcriber.start()
            recentConfidences = []
            lastActivation = Date()
            if !heard.isEmpty {
                detector.update(text: heard)
                detector.finishTurn()
            }
        }
    }

    func stop() {
        source.stop()
        queue.sync {
            probe?.cancel()
            probe = nil
            transcriber?.stop()
            detector.finishTurn()
        }
    }

    private func startProbe() {
        guard let candidates, probe == nil else { return }
        let probe = LanguageProbe(candidates: candidates, queue: queue)
        probe.onScores = { [weak self] scores in
            guard let self else { return }
            self.onLanguageScores?(self.speaker, scores)
        }
        self.probe = probe
        probe.start()
    }

    /// macOS concede un solo riconoscimento locale alla volta per processo: il flusso
    /// degli altri gira in un processo separato, la propria voce in questo.
    private func makeTranscriber(code: String, name: String) throws -> SpeechTranscribing {
        let locale = Locale(identifier: code)
        if speaker == .them {
            return try RemoteTranscriber(locale: locale, languageName: name, queue: queue)
        }
        return try Transcriber(locale: locale, languageName: name, queue: queue)
    }

    private func wire(_ transcriber: SpeechTranscribing) {
        transcriber.onUpdate = { [weak self] text, isFinal in
            guard let self else { return }
            if !self.loggedFirstText, !text.isEmpty {
                self.loggedFirstText = true
                Log.info("Prima trascrizione \(self.speaker.label): \(text.prefix(60))")
            }
            self.detector.update(text: text)
            if isFinal {
                // Il riconoscitore ha deciso che la frase è finita: il turno si chiude qui.
                self.detector.finishTurn()
                self.transcriber?.ensureRequest()
            }
        }
        transcriber.onConfidence = { [weak self] confidence in
            self?.track(confidence: confidence)
        }
        transcriber.onFailure = { [weak self] message in
            guard let self else { return }
            self.onFailure?(self.speaker, message)
        }
    }

    /// Lingua incerta per troppi turni di fila: si torna a rilevare.
    private func track(confidence: Double) {
        guard candidates != nil else { return }
        recentConfidences.append(confidence)
        if recentConfidences.count > Config.languageRedetectTurns {
            recentConfidences.removeFirst()
        }
        guard recentConfidences.count == Config.languageRedetectTurns else { return }
        let mean = recentConfidences.reduce(0, +) / Double(recentConfidences.count)
        guard mean < Config.languageRedetectConfidence,
              Date().timeIntervalSince(lastActivation) > Config.languageRedetectCooldownSeconds else { return }
        Log.info("Lingua incerta su \(speaker.label) (confidenza \(String(format: "%.2f", mean))): rilevo di nuovo")
        recentConfidences = []
        transcriber?.stop()
        transcriber = nil
        detector.finishTurn()
        startProbe()
    }

    /// Una richiesta troppo lunga viene chiusa nella prima pausa utile.
    private func rotateRequestIfStale(_ transcriber: SpeechTranscribing) {
        let age = transcriber.secondsSinceRequestStart
        guard age > Config.recognitionRequestMaxSeconds else { return }
        // Nella prima pausa dopo 50 s; a 60 s comunque, anche a metà frase.
        guard detector.secondsSinceLastChange > Config.requestRotationPauseSeconds
                || age > Config.recognitionRequestHardMaxSeconds else { return }
        if detector.hasOpenTurn {
            detector.finishTurn() // → onUtterance → restart
        } else {
            transcriber.restart()
        }
    }
}
