import AVFoundation
import Speech

/// Riconoscimento vocale locale (Speech framework, on-device) su un flusso di buffer.
/// Tutti i metodi vanno chiamati sulla coda passata a `init`; anche i callback arrivano lì.
final class Transcriber {
    /// Testo corrente della richiesta in corso e se il riconoscitore la considera chiusa.
    var onUpdate: ((_ text: String, _ isFinal: Bool) -> Void)?

    private let recognizer: SFSpeechRecognizer
    private let queue: DispatchQueue
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Cresce a ogni richiesta aperta o chiusa: i callback di richieste vecchie vengono ignorati.
    private var generation = 0
    private var running = false
    private var requestStart = Date()
    private var consecutiveErrors = 0

    var secondsSinceRequestStart: TimeInterval { Date().timeIntervalSince(requestStart) }

    init(queue: DispatchQueue) throws {
        self.queue = queue
        let language = Settings.languageName(for: Settings.languageCode)
        guard let recognizer = SFSpeechRecognizer(locale: Settings.locale) else {
            throw CopilotError.localeUnavailable(language: language)
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw CopilotError.onDeviceUnavailable(language: language)
        }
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
    }

    /// Chiude la richiesta in corso e ne apre una nuova: testi puliti, richieste corte.
    func restart() {
        guard running else { return }
        cancelRequest()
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
                guard currentGeneration == self.generation else { return }
                if let result {
                    self.consecutiveErrors = 0
                    if result.isFinal {
                        self.request = nil
                        self.task = nil
                    }
                    self.onUpdate?(result.bestTranscription.formattedString, result.isFinal)
                } else if let error {
                    self.handle(error: error)
                }
            }
        }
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
        consecutiveErrors += 1
        if consecutiveErrors >= Config.maxConsecutiveRecognitionErrors {
            running = false
            Log.error("Riconoscimento fermato dopo \(consecutiveErrors) errori di fila: \(error.localizedDescription)")
            return
        }
        Log.info("Riconoscimento: \(error.localizedDescription). Riparto.")
        queue.asyncAfter(deadline: .now() + Config.recognitionRetryDelaySeconds) { [weak self] in
            self?.ensureRequest()
        }
    }
}
