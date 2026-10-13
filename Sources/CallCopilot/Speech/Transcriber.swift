import AVFoundation
import Speech

/// Riconoscimento vocale locale (Speech framework, on-device) su un flusso di buffer.
/// Tutti i metodi vanno chiamati sulla coda passata a `init`; anche i callback arrivano lì.
final class Transcriber: SpeechTranscribing {
    /// Testo corrente della richiesta in corso e se il riconoscitore la considera chiusa.
    var onUpdate: ((_ text: String, _ isFinal: Bool) -> Void)?
    /// Confidenza media (0-1) di ogni richiesta chiusa, quando il riconoscitore la fornisce.
    var onConfidence: ((Double) -> Void)?
    /// Il riconoscimento si è fermato da solo (troppi errori ravvicinati): da dire all'utente.
    var onFailure: ((String) -> Void)?

    private let recognizer: SFSpeechRecognizer
    private let queue: DispatchQueue
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Cresce a ogni richiesta aperta o annullata: i callback di richieste vecchie vengono ignorati…
    private var generation = 0
    /// …tranne quelli delle richieste chiuse a fine turno, di cui aspettiamo il risultato finale.
    private var finishing: [Int: SFSpeechRecognitionTask] = [:]
    private var running = false
    private var requestStart = Date()
    private var consecutiveErrors = 0
    private var lastErrorAt = Date.distantPast

    var secondsSinceRequestStart: TimeInterval { Date().timeIntervalSince(requestStart) }

    init(locale: Locale, languageName: String, queue: DispatchQueue) throws {
        self.queue = queue
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw CopilotError.localeUnavailable(language: languageName)
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw CopilotError.onDeviceUnavailable(language: languageName)
        }
        // I risultati arrivano sulla coda del flusso, non sulla coda principale: così
        // funziona anche nel processo riconoscitore, che non ha un run loop.
        let callbacks = OperationQueue()
        callbacks.maxConcurrentOperationCount = 1
        callbacks.underlyingQueue = queue
        recognizer.queue = callbacks
        self.recognizer = recognizer
    }

    func start() {
        guard !running else { return }
        running = true
        consecutiveErrors = 0
        beginRequest()
    }

    func stop() {
        running = false
        cancelRequest()
        for task in finishing.values {
            task.cancel()
        }
        finishing = [:]
    }

    /// Chiude la richiesta in corso (il suo risultato finale porterà la confidenza)
    /// e ne apre subito una nuova: testi puliti, richieste corte.
    func restart() {
        guard running else { return }
        finishRequest()
        beginRequest()
    }

    /// Apre una richiesta se non ce n'è una (dopo un risultato finale o un errore).
    func ensureRequest() {
        guard running, request == nil else { return }
        beginRequest()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request?.append(buffer)
    }

    private func beginRequest() {
        generation += 1
        let currentGeneration = generation
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        self.request = request
        requestStart = Date()
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            self.queue.async {
                if self.finishing[currentGeneration] != nil {
                    // Richiesta chiusa a fine turno: il testo è già stato usato, resta la confidenza.
                    if let result, result.isFinal {
                        self.finishing[currentGeneration] = nil
                        if let confidence = result.meanConfidence {
                            self.onConfidence?(confidence)
                        }
                    } else if error != nil {
                        self.finishing[currentGeneration] = nil
                    }
                    return
                }
                guard currentGeneration == self.generation else { return }
                if let result {
                    self.consecutiveErrors = 0
                    if result.isFinal {
                        self.request = nil
                        self.task = nil
                        if let confidence = result.meanConfidence {
                            self.onConfidence?(confidence)
                        }
                    }
                    self.onUpdate?(result.bestTranscription.formattedString, result.isFinal)
                } else if let error {
                    self.handle(error: error)
                }
            }
        }
    }

    /// Chiude l'audio della richiesta corrente e la lascia finire da sola.
    private func finishRequest() {
        guard let request, let task else { return }
        if finishing.count >= 5, let oldest = finishing.keys.min() {
            finishing[oldest]?.cancel()
            finishing[oldest] = nil
        }
        finishing[generation] = task
        request.endAudio()
        self.request = nil
        self.task = nil
    }

    private func cancelRequest() {
        generation += 1
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }

    private func handle(error: Error) {
        cancelRequest()
        guard running else { return }
        if Date().timeIntervalSince(lastErrorAt) > Config.recognitionErrorWindowSeconds {
            consecutiveErrors = 0
        }
        lastErrorAt = Date()
        consecutiveErrors += 1
        if consecutiveErrors >= Config.maxConsecutiveRecognitionErrors {
            running = false
            Log.error("Riconoscimento fermato dopo \(consecutiveErrors) errori di fila: \(error.localizedDescription)")
            onFailure?(error.localizedDescription)
            return
        }
        Log.info("Riconoscimento: \(error.localizedDescription). Riparto.")
        queue.asyncAfter(deadline: .now() + Config.recognitionRetryDelaySeconds) { [weak self] in
            self?.ensureRequest()
        }
    }
}
