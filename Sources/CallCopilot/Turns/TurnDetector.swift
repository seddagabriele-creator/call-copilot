import Foundation

/// Trasforma il testo parziale di un flusso in turni chiusi: un turno finisce
/// quando il testo non cambia per `endOfTurnSilenceSeconds`.
/// Tutti i metodi vanno chiamati sulla coda passata a `init`.
final class TurnDetector {
    let speaker: Speaker
    var onPartial: ((String) -> Void)?
    var onUtterance: ((Utterance) -> Void)?

    private let queue: DispatchQueue
    private var currentText = ""
    private var turnStart: Date?
    private var lastChange: Date?
    private var timer: DispatchSourceTimer?

    init(speaker: Speaker, queue: DispatchQueue) {
        self.speaker = speaker
        self.queue = queue
    }

    var hasOpenTurn: Bool { turnStart != nil }

    var secondsSinceLastChange: TimeInterval {
        guard let lastChange else { return .infinity }
        return Date().timeIntervalSince(lastChange)
    }

    func update(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != currentText else { return }
        if turnStart == nil { turnStart = Date() }
        currentText = trimmed
        lastChange = Date()
        onPartial?(trimmed)
        armTimer()
    }

    /// Chiude il turno in corso, se c'è.
    func finishTurn() {
        timer?.cancel()
        timer = nil
        guard let start = turnStart, !currentText.isEmpty else {
            reset()
            return
        }
        let words = currentText.split { $0.isWhitespace }.count
        let utterance = Utterance(speaker: speaker, text: currentText, start: start, end: Date(), wordCount: words)
        reset()
        onUtterance?(utterance)
    }

    private func reset() {
        currentText = ""
        turnStart = nil
        lastChange = nil
    }

    private func armTimer() {
        timer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Config.endOfTurnSilenceSeconds)
        timer.setEventHandler { [weak self] in
            guard let self, self.secondsSinceLastChange >= Config.endOfTurnSilenceSeconds - 0.05 else { return }
            self.finishTurn()
        }
        timer.resume()
        self.timer = timer
    }
}
