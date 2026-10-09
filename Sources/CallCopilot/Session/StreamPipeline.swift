import AVFoundation

/// Un flusso audio → trascrizione → turni, tutto su una coda seriale.
final class StreamPipeline {
    let speaker: Speaker
    var onPartial: ((Speaker, String) -> Void)?
    var onUtterance: ((Utterance) -> Void)?

    private let queue: DispatchQueue
    private let source: AudioSource
    private let transcriber: Transcriber
    private let detector: TurnDetector

    init(speaker: Speaker, source: AudioSource) throws {
        self.speaker = speaker
        self.source = source
        queue = DispatchQueue(label: "it.callcopilot.stream.\(speaker.rawValue)")
        transcriber = try Transcriber(queue: queue)
        detector = TurnDetector(speaker: speaker, queue: queue)

        source.onBuffer = { [weak self] buffer in
            guard let self else { return }
            self.queue.async {
                self.transcriber.append(buffer)
                self.rotateRequestIfStale()
            }
        }
        transcriber.onUpdate = { [weak self] text, isFinal in
            guard let self else { return }
            self.detector.update(text: text)
            if isFinal {
                // Il riconoscitore ha deciso che la frase è finita: il turno si chiude qui.
                self.detector.finishTurn()
                self.transcriber.ensureRequest()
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
            self.transcriber.restart()
        }
    }

    func start() async throws {
        queue.sync { transcriber.start() }
        try await source.start()
    }

    func stop() {
        source.stop()
        queue.sync {
            transcriber.stop()
            detector.finishTurn()
        }
    }

    /// Una richiesta troppo lunga viene chiusa nella prima pausa utile.
    private func rotateRequestIfStale() {
        guard transcriber.secondsSinceRequestStart > Config.recognitionRequestMaxSeconds,
              detector.secondsSinceLastChange > Config.requestRotationPauseSeconds else { return }
        if detector.hasOpenTurn {
            detector.finishTurn() // → onUtterance → restart
        } else {
            transcriber.restart()
        }
    }
}
