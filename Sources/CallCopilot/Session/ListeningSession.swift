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
    /// Nome della lingua in uso (o "rilevo la lingua…"), per la barra dei menu.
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
    private var languageDecided = false
    private var probeReports: [Speaker: [LanguageProbe.Score]] = [:]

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
            languageDecided = false
            probeReports = [:]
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

    private func handleScores(speaker: Speaker, scores: [LanguageProbe.Score]) {
        guard !languageDecided else { return }
        probeReports[speaker] = scores
        let summary = scores.map { score in
            "\(score.code) \(format(score.total)) (conf \(format(score.confidence)), testo \(format(score.languageMatch)), \(score.words) parole)"
        }
        Log.info("Lingua, flusso \(speaker.label): \(summary.joined(separator: " · "))")

        if let best = scores.max(by: { $0.total < $1.total }),
           best.words >= Config.languageProbeMinWords, best.total > 0 {
            decide(code: best.code, reason: "rilevata su \(speaker.label)")
        } else if probeReports.count >= pipelines.count {
            decide(code: Config.defaultLanguageCode, reason: "non rilevata, uso la predefinita")
        }
    }

    private func decide(code: String, reason: String) {
        languageDecided = true
        let name = Settings.languageName(for: code)
        Log.info("Lingua: \(name) (\(reason))")
        onLanguageChange?(name)
        for pipeline in pipelines {
            do {
                try pipeline.activate(code: code, name: name)
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                Log.error("Trascrizione \(pipeline.speaker.label) non avviata: \(message)")
            }
        }
    }

    private func format(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    private func stopPipelines() {
        pipelines.forEach { $0.stop() }
        pipelines = []
    }
}
