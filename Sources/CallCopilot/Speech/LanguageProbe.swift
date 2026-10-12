import AVFoundation
import Foundation
import NaturalLanguage
import Speech

/// Ascolta i primi secondi con un riconoscitore per lingua e dà un punteggio a
/// ciascuna: confidenza del riconoscitore sul risultato finale, corretta da quanto
/// il testo prodotto somiglia davvero a quella lingua.
/// Tutti i metodi vanno chiamati sulla coda passata a `init`.
final class LanguageProbe {
    struct Candidate {
        let code: String
        let name: String
        let recognizer: SFSpeechRecognizer
    }

    struct Score {
        let code: String
        let text: String
        let words: Int
        /// Confidenza media del riconoscitore (0 se non disponibile).
        let confidence: Double
        /// Probabilità che il testo sia in quella lingua secondo NaturalLanguage.
        let languageMatch: Double

        var total: Double {
            confidence > 0 ? confidence * (0.5 + 0.5 * languageMatch) : 0.5 * languageMatch
        }
    }

    /// Chiamato una volta sola, con un punteggio per lingua.
    var onScores: (([Score]) -> Void)?

    private let candidates: [Candidate]
    private let queue: DispatchQueue
    private var requests: [String: SFSpeechAudioBufferRecognitionRequest] = [:]
    private var tasks: [String: SFSpeechRecognitionTask] = [:]
    private var partialText: [String: String] = [:]
    private var finalResults: [String: SFSpeechRecognitionResult] = [:]
    private var pending: Set<String> = []
    private var collecting = false
    private var done = false
    private var timer: DispatchSourceTimer?

    init(candidates: [Candidate], queue: DispatchQueue) {
        self.candidates = candidates
        self.queue = queue
    }

    func start() {
        for candidate in candidates {
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = true
            request.taskHint = .dictation
            requests[candidate.code] = request
            pending.insert(candidate.code)
            let code = candidate.code
            tasks[code] = candidate.recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                self.queue.async { self.handle(code: code, result: result, error: error) }
            }
        }
        arm(seconds: Config.languageProbeMaxSeconds) { [weak self] in self?.finishWindow() }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard !collecting, !done else { return }
        for request in requests.values {
            request.append(buffer)
        }
    }

    /// Il testo sentito nella lingua indicata, per non perdere le prime battute.
    func text(for code: String) -> String {
        finalResults[code]?.bestTranscription.formattedString ?? partialText[code] ?? ""
    }

    func cancel() {
        done = true
        timer?.cancel()
        timer = nil
        for task in tasks.values {
            task.cancel()
        }
        tasks = [:]
        requests = [:]
    }

    private func handle(code: String, result: SFSpeechRecognitionResult?, error: Error?) {
        guard !done else { return }
        if let result {
            let text = result.bestTranscription.formattedString
            partialText[code] = text
            if result.isFinal {
                finalResults[code] = result
                pending.remove(code)
                if collecting, pending.isEmpty { finish() }
            } else if !collecting, wordCount(text) >= Config.languageProbeWords {
                finishWindow()
            }
        } else if error != nil {
            pending.remove(code)
            if collecting, pending.isEmpty { finish() }
        }
    }

    /// Chiude l'audio: ogni riconoscitore produce il risultato finale con le confidenze.
    private func finishWindow() {
        guard !collecting, !done else { return }
        collecting = true
        for request in requests.values {
            request.endAudio()
        }
        arm(seconds: Config.languageProbeCollectSeconds) { [weak self] in self?.finish() }
    }

    private func finish() {
        guard !done else { return }
        let scores = candidates.map { candidate -> Score in
            let text = text(for: candidate.code)
            let confidence = finalResults[candidate.code].map(Self.meanConfidence) ?? 0
            return Score(
                code: candidate.code,
                text: text,
                words: wordCount(text),
                confidence: confidence,
                languageMatch: Self.languageMatch(text: text, code: candidate.code)
            )
        }
        cancel()
        onScores?(scores)
    }

    private func arm(seconds: TimeInterval, handler: @escaping () -> Void) {
        timer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + seconds)
        timer.setEventHandler(handler: handler)
        timer.resume()
        self.timer = timer
    }

    private func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace }.count
    }

    /// Confidenza media dei segmenti, pesata sulla durata.
    private static func meanConfidence(_ result: SFSpeechRecognitionResult) -> Double {
        let segments = result.bestTranscription.segments
        guard !segments.isEmpty else { return 0 }
        let totalDuration = segments.reduce(0.0) { $0 + $1.duration }
        guard totalDuration > 0 else {
            return segments.reduce(0.0) { $0 + Double($1.confidence) } / Double(segments.count)
        }
        return segments.reduce(0.0) { $0 + Double($1.confidence) * $1.duration } / totalDuration
    }

    private static func languageMatch(text: String, code: String) -> Double {
        guard !text.isEmpty, let prefix = code.split(separator: "-").first else { return 0 }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.languageHypotheses(withMaximum: 5)[NLLanguage(rawValue: String(prefix))] ?? 0
    }
}
