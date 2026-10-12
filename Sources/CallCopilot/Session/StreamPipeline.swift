import AVFoundation
import Foundation

/// Un flusso audio → trascrizione → turni, tutto su una coda seriale.
/// In modalità automatica parte con una sonda che ascolta in tutte le lingue;
/// la sessione decide la lingua e chiama `activate`.
final class StreamPipeline {
    enum LanguageMode {
        case fixed(code: String, name: String)
        case detect([LanguageProbe.Candidate])
    }

    let speaker: Speaker
    var onPartial: ((Speaker, String) -> Void)?
    var onUtterance: ((Utterance) -> Void)?
    var onLanguageScores: ((Speaker, [LanguageProbe.Score]) -> Void)?

    private let queue: DispatchQueue
    private let source: AudioSource
    private let detector: TurnDetector
    private var transcriber: Transcriber?
    private var probe: LanguageProbe?

    init(speaker: Speaker, source: AudioSource, language: LanguageMode) throws {
        self.speaker = speaker
        self.source = source
        queue = DispatchQueue(label: "it.callcopilot.stream.\(speaker.rawValue)")
        detector = TurnDetector(speaker: speaker, queue: queue)

        switch language {
        case .fixed(let code, let name):
            let transcriber = try Transcriber(locale: Locale(identifier: code), languageName: name, queue: queue)
            wire(transcriber)
            self.transcriber = transcriber
        case .detect(let candidates):
            probe = LanguageProbe(candidates: candidates, queue: queue)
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
            } else if let probe {
                probe.onScores = { [weak self] scores in
                    guard let self else { return }
                    self.onLanguageScores?(self.speaker, scores)
                }
                probe.start()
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
            let transcriber = try Transcriber(locale: Locale(identifier: code), languageName: name, queue: queue)
            wire(transcriber)
            self.transcriber = transcriber
            transcriber.start()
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

    private func wire(_ transcriber: Transcriber) {
        transcriber.onUpdate = { [weak self] text, isFinal in
            guard let self else { return }
            self.detector.update(text: text)
            if isFinal {
                // Il riconoscitore ha deciso che la frase è finita: il turno si chiude qui.
                self.detector.finishTurn()
                self.transcriber?.ensureRequest()
            }
        }
    }

    /// Una richiesta troppo lunga viene chiusa nella prima pausa utile.
    private func rotateRequestIfStale(_ transcriber: Transcriber) {
        guard transcriber.secondsSinceRequestStart > Config.recognitionRequestMaxSeconds,
              detector.secondsSinceLastChange > Config.requestRotationPauseSeconds else { return }
        if detector.hasOpenTurn {
            detector.finishTurn() // → onUtterance → restart
        } else {
            transcriber.restart()
        }
    }
}
