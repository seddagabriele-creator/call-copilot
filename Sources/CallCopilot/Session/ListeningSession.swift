import Foundation
import Speech

/// Una chiamata in ascolto: permessi, lingua, due flussi (io / l'altro), trascrizione su file.
final class ListeningSession {
    enum State {
        case idle
        case starting
        case listening
        case failed(String)
    }

    var onPartial: ((Speaker, String) -> Void)?
    var onStateChange: ((State) -> Void)?
    /// Lingue in uso (o "rilevo la lingua…"), per la barra dei menu.
    var onLanguageChange: ((String) -> Void)?

    private(set) var state: State = .idle {
        didSet { onStateChange?(state) }
    }

    var isRunning: Bool {
        if case .listening = state { return true }
        return false
    }

    private var pipelines: [StreamPipeline] = []
    private var store: TranscriptStore?
    private let decisions = DispatchQueue(label: "it.callcopilot.session")
    /// Lingua corrente di ogni flusso, in modalità automatica.
    private var languages: [Speaker: String] = [:]
    /// Flussi con sonda inconclusa, in attesa che l'altro decida.
    private var waiting: Set<Speaker> = []

    func start() {
        switch state {
        case .starting, .listening: return
        case .idle, .failed: break
        }
        state = .starting
        Task { await self.startAsync() }
    }

    func stop() {
        stopPipelines()
        store = nil
        if case .idle = state { return }
        state = .idle
        Log.info("Ascolto fermato")
    }

    private func startAsync() async {
        do {
            try await Permissions.request()
            let mode = try languageMode()
            let store = try TranscriptStore()
            let me = try StreamPipeline(speaker: .me, source: MicCapture(), language: mode)
            let them = try StreamPipeline(speaker: .them, source: SystemAudioCapture(), language: mode)
            for pipeline in [me, them] {
                pipeline.onPartial = { [weak self] speaker, text in
                    self?.onPartial?(speaker, text)
                }
                pipeline.onUtterance = { [weak self] utterance in
                    store.append(utterance)
                    self?.onPartial?(utterance.speaker, utterance.text)
                }
                pipeline.onLanguageScores = { [weak self] speaker, scores in
                    self?.decisions.async { self?.handleScores(speaker: speaker, scores: scores) }
                }
            }
            self.store = store
            languages = [:]
            waiting = []
            pipelines = [me, them]
            try await me.start()
            try await them.start()
            switch mode {
            case .fixed(_, let name):
                onLanguageChange?(name)
                Log.info("In ascolto in \(name). Trascrizione: \(store.fileURL.path)")
            case .detect(let candidates):
                onLanguageChange?("rilevo la lingua…")
                let names = candidates.map(\.name).joined(separator: ", ")
                Log.info("In ascolto, rilevo la lingua tra \(names). Trascrizione: \(store.fileURL.path)")
            }
            state = .listening
        } catch {
            stopPipelines()
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("Avvio fallito: \(message)")
            state = .failed(message)
        }
    }

    /// Lingua fissa dal menu, oppure rilevamento tra le lingue che hanno il modello scaricato.
    private func languageMode() throws -> StreamPipeline.LanguageMode {
        if !Settings.isAutomatic {
            return .fixed(code: Settings.languageCode, name: Settings.languageName(for: Settings.languageCode))
        }
        let candidates = Settings.languages.compactMap { language -> LanguageProbe.Candidate? in
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.code)),
                  recognizer.supportsOnDeviceRecognition else { return nil }
            return LanguageProbe.Candidate(code: language.code, name: language.name, recognizer: recognizer)
        }
        guard let only = candidates.first else {
            throw CopilotError.onDeviceUnavailable(language: Settings.languages.map { $0.name }.joined(separator: ", "))
        }
        if candidates.count == 1 {
            return .fixed(code: only.code, name: only.name)
        }
        return .detect(candidates)
    }

    /// Ogni flusso decide per sé. Se la sonda non conclude: la lingua che quel flusso
    /// aveva prima, altrimenti quella dell'altro flusso, altrimenti la predefinita.
    private func handleScores(speaker: Speaker, scores: [LanguageProbe.Score]) {
        let summary = scores.map { score in
            "\(score.code) \(format(score.total)) (conf \(format(score.confidence)), testo \(format(score.languageMatch)), \(score.words) parole)"
        }
        Log.info("Lingua, flusso \(speaker.label): \(summary.joined(separator: " · "))")

        if let best = scores.max(by: { $0.total < $1.total }),
           best.words >= Config.languageProbeMinWords, best.total > 0 {
            apply(code: best.code, to: speaker, reason: "rilevata")
            for other in waiting {
                apply(code: best.code, to: other, reason: "non rilevata, come \(speaker.label)")
            }
            waiting = []
        } else if let previous = languages[speaker] {
            apply(code: previous, to: speaker, reason: "non rilevata, resto su quella di prima")
        } else if let other = languages.first(where: { $0.key != speaker })?.value {
            apply(code: other, to: speaker, reason: "non rilevata, come l'altro flusso")
        } else {
            waiting.insert(speaker)
            if waiting.count >= pipelines.count {
                for pending in waiting {
                    apply(code: Config.defaultLanguageCode, to: pending, reason: "non rilevata, uso la predefinita")
                }
                waiting = []
            }
        }
    }

    private func apply(code: String, to speaker: Speaker, reason: String) {
        languages[speaker] = code
        let name = Settings.languageName(for: code)
        Log.info("Lingua \(speaker.label): \(name) (\(reason))")
        onLanguageChange?(languageLabel())
        guard let pipeline = pipelines.first(where: { $0.speaker == speaker }) else { return }
        do {
            try pipeline.activate(code: code, name: name)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("Trascrizione \(speaker.label) non avviata: \(message)")
        }
    }

    /// "Italiano" se tutti i flussi sono nella stessa lingua, altrimenti "IO Italiano · LORO English".
    private func languageLabel() -> String {
        let codes = Set(languages.values)
        if codes.count == 1, let only = codes.first {
            return Settings.languageName(for: only)
        }
        return [Speaker.me, .them]
            .compactMap { speaker in languages[speaker].map { "\(speaker.label) \(Settings.languageName(for: $0))" } }
            .joined(separator: " · ")
    }

    private func format(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    private func stopPipelines() {
        pipelines.forEach { $0.stop() }
        pipelines = []
    }
}
