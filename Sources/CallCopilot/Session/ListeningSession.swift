import Foundation
import Speech

/// Una chiamata in ascolto: permessi, lingua, due flussi (io / l'altro), trascrizione
/// su file e, se c'è un brief, il coach che parla con Claude.
final class ListeningSession {
    enum State {
        case idle
        case starting
        case listening
        /// Microfono e audio di sistema fermi, trascrizione e coach in attesa: si riprende.
        case paused
        case failed(String)
    }

    var onPartial: ((Speaker, String) -> Void)?
    var onStateChange: ((State) -> Void)?
    /// Lingue in uso (o "rilevo la lingua…"), per la barra dei menu.
    var onLanguageChange: ((String) -> Void)?
    var onCard: ((Card?) -> Void)?
    var onCoachStatus: ((String) -> Void)?
    /// Claude non risponde (testo per l'overlay) o ha ripreso (nil).
    var onCoachTrouble: ((String?) -> Void)?
    /// Avviso non bloccante (es. audio di sistema assente); nil quando rientra.
    var onWarning: ((String?) -> Void)?
    /// Il debrief a fine chiamata: stato per il menu, poi il debrief pronto.
    var onDebriefStatus: ((String) -> Void)?
    var onDebriefReady: ((Debrief) -> Void)?

    private(set) var state: State = .idle {
        didSet { onStateChange?(state) }
    }

    var isRunning: Bool {
        if case .listening = state { return true }
        return false
    }

    var isPaused: Bool {
        if case .paused = state { return true }
        return false
    }

    /// In ascolto o in pausa: c'è una chiamata aperta.
    var isActive: Bool { isRunning || isPaused }

    /// C'è un brief: a fine chiamata si parla di debrief, altrimenti di resoconto.
    var hasBrief: Bool { currentBrief != nil }

    /// Vale la pena chiedere il debrief? Solo per una chiamata vera.
    var isDebriefWorthIt: Bool {
        guard let store else { return false }
        return DebriefBuilder.isWorthIt(store: store, startedAt: listeningSince)
    }

    private var pipelines: [StreamPipeline] = []
    private var store: TranscriptStore?
    private var coach: CallCoach?
    private var currentBrief: Brief?
    private var currentMode: StreamPipeline.LanguageMode?
    private var listeningSince = Date()
    private let decisions = DispatchQueue(label: "it.callcopilot.session")
    /// Lingua corrente di ogni flusso, in modalità automatica.
    private var languages: [Speaker: String] = [:]
    /// Flussi con sonda inconclusa, in attesa che l'altro decida.
    private var waiting: Set<Speaker> = []
    /// Il permesso Registrazione schermo si azzera al massimo una volta per avvio dell'app:
    /// la seconda volta che manca, vuol dire che è stato appena concesso e serve riaprire.
    private var screenCaptureResetDone = false

    func start() {
        switch state {
        case .starting, .listening: return
        case .paused: resume(); return
        case .idle, .failed: break
        }
        state = .starting
        Task { await self.startAsync() }
    }

    /// Pausa: i flussi audio si fermano, trascrizione e coach restano dove sono.
    func pause() {
        guard isRunning else { return }
        stopPipelines()
        coach?.pause()
        onCard?(nil)
        state = .paused
        Log.info("Ascolto in pausa")
    }

    /// Riprende dalla pausa: stessi file, stesso brief, stessa sessione Claude.
    func resume() {
        guard isPaused, let mode = currentMode, let store else { return }
        state = .starting
        Task {
            do {
                let (me, them) = try makePipelines(mode: mode, store: store)
                pipelines = [me, them]
                try await me.start()
                await startSystemAudio(them)
                coach?.resume()
                state = .listening
                Log.info("Ascolto ripreso")
            } catch {
                stopPipelines()
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                Log.error("Ripresa fallita: \(message)")
                state = .failed(message)
            }
        }
    }

    /// Ferma tutto. Con `debrief` (il caso normale: l'utente ha chiuso la chiamata) parte
    /// il debrief; falso quando si riparte subito, come al cambio di lingua.
    func stop(debrief: Bool = true) {
        let wasListening = isActive
        let store = self.store
        let cards = coach?.shownCardsSnapshot() ?? []
        let brief = currentBrief
        let startedAt = listeningSince
        coach?.stop()
        coach = nil
        onCard?(nil)
        onCoachTrouble?(nil)
        stopPipelines()
        self.store = nil
        onWarning?(nil)
        if case .idle = state { return }
        state = .idle
        onCoachStatus?("Claude: fermo")
        Log.info("Ascolto fermato")
        if debrief, wasListening, let store {
            startDebrief(brief: brief, store: store, cards: cards, startedAt: startedAt)
        }
    }

    /// Opus legge brief, trascrizione e schede e scrive il debrief; il menu lo dice.
    private func startDebrief(brief: Brief?, store: TranscriptStore, cards: [String], startedAt: Date) {
        guard DebriefBuilder.isWorthIt(store: store, startedAt: startedAt) else {
            Log.info("Debrief saltato: chiamata troppo corta o senza l'altra parte")
            return
        }
        onDebriefStatus?("Debrief: Opus sta scrivendo…")
        Task {
            do {
                let debrief = try await DebriefBuilder.build(brief: brief, store: store, cards: cards, startedAt: startedAt)
                self.onDebriefStatus?("Debrief pronto: apri")
                self.onDebriefReady?(debrief)
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                Log.error("Debrief non scritto: \(message)")
                self.onDebriefStatus?("Debrief: \(message)")
            }
        }
    }

    private func startAsync() async {
        do {
            try await Permissions.request()
            onWarning?(nil)
            let brief = Brief.loadCurrent()
            currentBrief = brief
            listeningSince = Date()
            let languageCode = brief?.languageCode ?? Settings.languageCode
            let mode = try languageMode(for: languageCode)
            currentMode = mode
            let store = try TranscriptStore(startedAt: listeningSince)
            self.store = store
            let (me, them) = try makePipelines(mode: mode, store: store)
            languages = [:]
            waiting = []
            pipelines = [me, them]
            try await me.start()
            if !Permissions.screenCapturePreflight(), !screenCaptureResetDone {
                screenCaptureResetDone = true
                Permissions.resetScreenCaptureApproval()
            }
            await startSystemAudio(them)
            switch mode {
            case .fixed(_, let name):
                onLanguageChange?(name)
                Log.info("In ascolto in \(name). Trascrizione: \(store.fileURL.path)")
            case .detect(let candidates):
                onLanguageChange?("rilevo la lingua…")
                let names = candidates.map(\.name).joined(separator: ", ")
                Log.info("In ascolto, rilevo la lingua tra \(names). Trascrizione: \(store.fileURL.path)")
            }
            startCoach(brief: brief)
            state = .listening
        } catch {
            stopPipelines()
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("Avvio fallito: \(message)")
            state = .failed(message)
        }
    }

    /// I due flussi, microfono e audio di sistema, collegati a trascrizione e coach.
    private func makePipelines(mode: StreamPipeline.LanguageMode, store: TranscriptStore) throws -> (StreamPipeline, StreamPipeline) {
        let me = try StreamPipeline(speaker: .me, source: MicCapture(), language: mode)
        let systemAudio = SystemAudioCapture()
        // Il flusso riparte da solo; il menu lo dice solo se non ci riesce subito.
        systemAudio.onWarning = { [weak self] warning in self?.onWarning?(warning) }
        let them = try StreamPipeline(speaker: .them, source: systemAudio, language: mode)
        for pipeline in [me, them] {
            pipeline.onPartial = { [weak self] speaker, text in
                self?.onPartial?(speaker, text)
                self?.coach?.notePartial(speaker: speaker, text: text)
            }
            pipeline.onUtterance = { [weak self] utterance in
                store.append(utterance)
                self?.onPartial?(utterance.speaker, utterance.text)
                self?.coach?.noteUtterance(utterance)
            }
            pipeline.onLanguageScores = { [weak self] speaker, scores in
                self?.decisions.async { self?.handleScores(speaker: speaker, scores: scores) }
            }
            pipeline.onFailure = { [weak self] speaker, message in
                self?.onWarning?("Trascrizione \(speaker.label) ferma: \(message). Ferma e riavvia l'ascolto.")
            }
        }
        return (me, them)
    }

    /// L'audio di sistema passa dalla Registrazione schermo, che macOS a volte mostra
    /// concessa e poi nega (permesso salvato per un'altra copia dell'app). Non ci si
    /// fida del "preflight": si prova la cattura vera e, se fallisce, si va avanti con
    /// il solo microfono, si scrive nel log il motivo esatto e si avvisa nel menu.
    private func startSystemAudio(_ pipeline: StreamPipeline) async {
        do {
            try await pipeline.start()
        } catch {
            pipeline.stop()
            pipelines.removeAll { $0 === pipeline }
            let nsError = error as NSError
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("Audio di sistema non avviato: \(message) [\(nsError.domain) \(nsError.code)]. "
                + "Preflight Registrazione schermo: \(Permissions.screenCapturePreflight()). App: \(Bundle.main.bundleURL.path)")
            if SystemAudioCapture.isPermissionError(error) {
                Log.error(CopilotError.screenCaptureDenied.errorDescription ?? "")
                Permissions.requestScreenCapture()
                onWarning?("Solo microfono: consenti Registrazione schermo, poi Esci e riapri")
            } else {
                onWarning?("Solo microfono: audio di sistema non disponibile")
            }
        }
    }

    /// Senza brief si trascrive e basta. Con il brief parte la sessione Claude Code
    /// con prompts/live.md e il brief come system prompt, e il coach la guida.
    private func startCoach(brief: Brief?) {
        guard let brief else {
            onCoachStatus?("Claude: nessun brief, solo trascrizione")
            Log.info("Nessun brief attivo: solo trascrizione")
            return
        }
        guard let livePrompt = Resources.prompt("live") else {
            onCoachStatus?("Claude: prompt live non trovato nell'app")
            Log.error("prompts/live.md non trovato")
            return
        }
        // Regole generali, poi quelle del tipo di chiamata, poi il brief: ognuno vince sul precedente.
        var system = livePrompt
        if let kindPrompt = Resources.prompt("live-\(brief.kind.rawValue)") {
            system += "\n\n" + kindPrompt
        }
        system = system.replacingOccurrences(of: "{{NOME}}", with: Settings.userName)
            + "\n\n# Brief della chiamata (\(brief.kind.title), \(Settings.languageName(for: brief.languageCode)))\n\n"
            + "Lingua della chiamata: \(Settings.languageName(for: brief.languageCode)). "
            + "Tutto quello che va a schermo (`ask`, `points`, `phrase`) è in questa lingua.\n\n"
            + brief.body
        let makeClaude: (Bool) throws -> ClaudeSession = { lean in
            try ClaudeSession(systemPrompt: system, model: Config.claudeLiveModel, lean: lean)
        }
        do {
            let coach = CallCoach(claude: try makeClaude(true), makeClaude: makeClaude)
            coach.onCard = { [weak self] card in self?.onCard?(card) }
            coach.onStatus = { [weak self] status in self?.onCoachStatus?(status) }
            coach.onTrouble = { [weak self] trouble in self?.onCoachTrouble?(trouble) }
            self.coach = coach
            coach.start()
            onCoachStatus?("Claude: avvio…")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("Coach non avviato: \(message)")
            onCoachStatus?("Claude: \(message)")
        }
    }

    /// Lingua fissa (dal brief o dal menu), oppure rilevamento tra le lingue che hanno il modello.
    private func languageMode(for languageCode: String) throws -> StreamPipeline.LanguageMode {
        if languageCode != Settings.autoLanguageCode {
            return .fixed(code: Settings.onDeviceCode(for: languageCode), name: Settings.languageName(for: languageCode))
        }
        let candidates = Settings.languages.compactMap { language -> LanguageProbe.Candidate? in
            let code = Settings.onDeviceCode(for: language.code)
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: code)),
                  recognizer.supportsOnDeviceRecognition else { return nil }
            return LanguageProbe.Candidate(code: code, name: language.name, recognizer: recognizer)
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
