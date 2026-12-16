import Foundation

/// Il coach in diretta: raccoglie le battute, decide quando interpellare Claude,
/// filtra le risposte e le manda all'overlay. Tutto sulla sua coda seriale.
final class CallCoach {
    enum Event {
        case start
        /// L'altra parte ha finito di parlare: qui nascono quasi tutte le schede.
        case endOfTurn
        /// L'utente ha finito di parlare: il coach rilegge per correggere o frenare, mai per proporre.
        case meTurn
        case silence

        var label: String {
            switch self {
            case .start: return "inizio"
            case .endOfTurn: return "fine_turno"
            case .meTurn: return "fine_turno_io"
            case .silence: return "silenzio"
            }
        }

        var priority: Int {
            switch self {
            case .start: return 0
            case .silence: return 1
            case .meTurn: return 2
            case .endOfTurn: return 3
            }
        }
    }

    var onCard: ((Card?) -> Void)?
    var onStatus: ((String) -> Void)?
    /// Claude non risponde (testo da mostrare) o ha ripreso (nil): l'assenza di schede
    /// deve voler dire "niente da dire", mai "si è rotto qualcosa".
    var onTrouble: ((String?) -> Void)?

    private var claude: ClaudeSession
    /// Riapre la sessione Claude Code; l'argomento dice se in versione leggera.
    private let makeClaude: (Bool) throws -> ClaudeSession
    private let queue = DispatchQueue(label: "it.callcopilot.coach")
    private let startedAt = Date()
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private var deltaLines: [String] = []
    /// Le battute dell'ultimo invio: se fallisce tornano in coda.
    private var sentLines: [String] = []
    /// Le ultime battute della chiamata, per una sessione riaperta.
    private var recentLines: [String] = []
    private var turnID = 0
    private var handledTurn = 0
    private var failures = 0
    private var restarts = 0
    private var repliesFromSession = 0
    private var lean = true
    private var needsRecap = false
    private var troubled = false
    private var stopped = false
    private var inFlight = false
    private var pendingEvent: Event?
    private var currentCard: Card?
    private var recentTexts: [(text: String, at: Date)] = []
    private var covered: Set<String> = []
    /// Le schede mostrate, con l'orario: Claude le rivede per non ripetersi, il debrief le giudica.
    private var shownCards: [String] = []
    private var hideTimer: DispatchSourceTimer?
    private var lastSendAt = Date.distantPast
    private var lastMeTurnAt = Date.distantPast
    private var tickTimer: DispatchSourceTimer?

    private var paused = false
    /// Finché l'altra parte non ha detto niente la chiamata non è cominciata: la scheda
    /// di apertura resta, niente silenzi, niente riletture di quello che dice l'utente.
    private var themHasSpoken = false
    private var lastAnyPartial = Date()
    private var silenceSent = false

    init(claude: ClaudeSession, makeClaude: @escaping (Bool) throws -> ClaudeSession) {
        self.claude = claude
        self.makeClaude = makeClaude
    }

    func start() {
        queue.async {
            self.trigger(.start)
            self.startTick()
        }
    }

    /// In pausa niente eventi e nessuna scheda.
    func pause() {
        queue.async {
            self.paused = true
            self.tickTimer?.cancel()
            self.tickTimer = nil
            self.show(nil)
        }
    }

    func resume() {
        queue.async {
            self.paused = false
            self.lastAnyPartial = Date()
            self.silenceSent = false
            self.startTick()
        }
    }

    func stop() {
        queue.async {
            self.stopped = true
            self.tickTimer?.cancel()
            self.tickTimer = nil
            self.hideTimer?.cancel()
            self.hideTimer = nil
            self.claude.close()
            if !self.covered.isEmpty {
                Log.info("coach: punti del brief coperti: \(self.covered.sorted().joined(separator: ", "))")
            }
        }
    }

    func shownCardsSnapshot() -> [String] {
        queue.sync { shownCards }
    }

    func noteUtterance(_ utterance: Utterance) {
        queue.async {
            let line = "[\(self.timeFormatter.string(from: utterance.start))] \(utterance.speaker.label): \(utterance.text)"
            self.deltaLines.append(line)
            self.recentLines.append(line)
            if self.recentLines.count > Config.coachRecapLines {
                self.recentLines.removeFirst(self.recentLines.count - Config.coachRecapLines)
            }
            switch utterance.speaker {
            case .them:
                self.noteThemSpoke()
                if utterance.wordCount >= Config.minWordsForEvent {
                    self.trigger(.endOfTurn)
                }
            case .me:
                // Una risposta lunga si spezza in molti turni: una rilettura ogni tanto basta.
                guard self.themHasSpoken, utterance.wordCount >= Config.minWordsForEvent else { return }
                let now = Date()
                guard now.timeIntervalSince(self.lastMeTurnAt) >= Config.meTurnMinIntervalSeconds else { return }
                self.lastMeTurnAt = now
                self.trigger(.meTurn)
            }
        }
    }

    func notePartial(speaker: Speaker, text: String) {
        queue.async {
            self.lastAnyPartial = Date()
            self.silenceSent = false
        }
    }

    // MARK: Eventi

    private func noteThemSpoke() {
        guard !themHasSpoken else { return }
        themHasSpoken = true
        lastAnyPartial = Date()
        if let card = currentCard, hideTimer == nil {
            armHideTimer(for: card)
        }
    }

    private func tick() {
        guard themHasSpoken else { return }
        let now = Date()
        if now.timeIntervalSince(startedAt) > Config.quietStartSeconds, !silenceSent,
           now.timeIntervalSince(lastAnyPartial) > Config.silenceSeconds {
            silenceSent = true
            trigger(.silence)
        }
    }

    private func trigger(_ event: Event) {
        if paused { return }
        if inFlight {
            if let pending = pendingEvent, pending.priority >= event.priority { return }
            pendingEvent = event
            return
        }
        send(event)
    }

    private func send(_ event: Event) {
        inFlight = true
        lastSendAt = Date()
        turnID += 1
        let turn = turnID
        var lines: [String] = []
        if needsRecap {
            needsRecap = false
            lines.append("ripresa: la sessione è ripartita a chiamata in corso. Qui sotto le ultime battute.")
            if !covered.isEmpty {
                lines.append("punti del brief già coperti: \(covered.sorted().joined(separator: ", "))")
            }
        }
        lines.append(contentsOf: deltaLines)
        let history = shownCards.suffix(Config.shownCardsInContext)
        if !history.isEmpty {
            lines.append("schede già mostrate:")
            lines.append(contentsOf: history)
        }
        if let card = currentCard {
            lines.append("scheda visibile (\(card.kind.rawValue)): \(card.summary)")
        }
        lines.append("evento: \(event.label)")
        let message = lines.joined(separator: "\n")
        sentLines = deltaLines
        deltaLines = []
        onStatus?("Claude: \(event.label)…")
        Log.info("coach → \(event.label) (\(message.count) caratteri)")
        let claude = self.claude
        Task {
            do {
                // La scheda si mostra appena il testo è completo; il turno si chiude dopo.
                let reply = try await claude.send(message) { [weak self] text in
                    guard CoachReply.parse(text) != nil else { return false }
                    self?.queue.async { self?.handle(reply: text, turn: turn) }
                    return true
                }
                self.queue.async {
                    self.handle(reply: reply, turn: turn)
                    guard turn == self.turnID else { return }
                    self.finishTurn()
                }
            } catch {
                self.queue.async { self.fail(event: event, error: error, turn: turn) }
            }
        }
    }

    /// Chiamata due volte per turno, quando va bene: appena il testo è completo e alla
    /// chiusura del turno. Conta la prima.
    private func handle(reply: String, turn: Int) {
        guard turn == turnID, handledTurn != turn, !stopped else { return }
        guard let parsed = CoachReply.parse(reply) else {
            Log.error("coach: risposta non valida: \(reply.prefix(300))")
            onStatus?("Claude: risposta non valida")
            return
        }
        handledTurn = turn
        failures = 0
        repliesFromSession += 1
        if troubled {
            troubled = false
            onTrouble?(nil)
        }
        let seconds = String(format: "%.1f", Date().timeIntervalSince(lastSendAt))
        onStatus?("Claude: pronto (\(seconds) s)")
        switch parsed {
        case .none(let reason, let done):
            covered.formUnion(done)
            Log.info("coach ← none (\(reason)) \(seconds)s")
            // Claude ha risposto e la scheda resta: il limite di sicurezza riparte.
            if let card = currentCard, themHasSpoken {
                armHideTimer(for: card)
            }
        case .clear(let done):
            covered.formUnion(done)
            Log.info("coach ← clear \(seconds)s")
            show(nil)
        case .card(let card):
            covered.formUnion(card.done)
            Log.info("coach ← \(card.kind.rawValue): \(card.summary) (\(card.reason)) \(seconds)s")
            consider(card)
        }
    }

    private func finishTurn() {
        inFlight = false
        if let next = pendingEvent {
            pendingEvent = nil
            send(next)
        }
    }

    /// Un turno fallito: le battute tornano in coda e si riprova. Se la sessione è
    /// morta, o gli errori si ripetono, si riapre.
    private func fail(event: Event, error: Error, turn: Int) {
        guard turn == turnID, !stopped else { return }
        // La scheda è già arrivata: è mancata solo la chiusura del turno.
        if handledTurn == turn {
            Log.info("coach: turno chiuso in ritardo (\(error.localizedDescription))")
            finishTurn()
            return
        }
        Log.error("coach: \(error.localizedDescription)")
        onStatus?("Claude: \(error.localizedDescription)")
        deltaLines = sentLines + deltaLines
        sentLines = []
        failures += 1
        troubled = true
        onTrouble?("Claude non risponde: riprovo.")
        var retry = failures <= Config.coachRestartAfterFailures
        if !claude.isRunning || failures >= Config.coachRestartAfterFailures {
            retry = restartClaude()
        }
        inFlight = false
        guard !paused else { return }
        if retry {
            let pending = pendingEvent
            pendingEvent = nil
            send(pending.map { $0.priority >= event.priority ? $0 : event } ?? event)
        } else {
            finishTurn()
        }
    }

    /// Riapre la sessione Claude Code a chiamata in corso: il primo messaggio porta le
    /// ultime battute, i punti coperti e le schede già mostrate. Falso se non si può.
    private func restartClaude() -> Bool {
        guard restarts < Config.coachMaxRestarts else {
            Log.error("coach: troppe riaperture, mi fermo")
            onTrouble?("Claude fermo: niente schede. Ferma e riavvia l'ascolto.")
            return false
        }
        restarts += 1
        claude.close()
        // Una sessione leggera che non ha mai risposto: forse questa versione di Claude
        // Code non conosce quelle opzioni. Si riparte senza.
        if repliesFromSession == 0 { lean = false }
        do {
            claude = try makeClaude(lean)
        } catch {
            Log.error("coach: sessione non riaperta: \(error.localizedDescription)")
            onTrouble?("Claude fermo: niente schede. Ferma e riavvia l'ascolto.")
            return false
        }
        Log.info("coach: sessione Claude Code riaperta (\(restarts) di \(Config.coachMaxRestarts))")
        repliesFromSession = 0
        failures = 0
        deltaLines = recentLines
        sentLines = []
        needsRecap = true
        return true
    }

    // MARK: Filtro

    private func consider(_ card: Card) {
        let now = Date()
        recentTexts.removeAll { now.timeIntervalSince($0.at) > Config.cardDedupSeconds }
        if recentTexts.contains(where: { $0.text == card.text }) {
            Log.info("coach: scheda scartata, già mostrata")
            return
        }
        recentTexts.append((text: card.text, at: now))
        show(card)
    }

    private func show(_ card: Card?) {
        currentCard = card
        onCard?(card)
        hideTimer?.cancel()
        hideTimer = nil
        guard let card else { return }
        shownCards.append("[\(timeFormatter.string(from: Date()))] \(card.kind.rawValue): \(card.summary)")
        if themHasSpoken {
            armHideTimer(for: card)
        }
    }

    /// La scheda resta finché il coach non la toglie: il timer è solo la rete di sicurezza
    /// se Claude non risponde più, e riparte a ogni sua risposta. Prima che l'altra parte parli non c'è: la scheda di
    /// apertura deve restare finché la chiamata non comincia.
    private func armHideTimer(for card: Card) {
        hideTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Config.cardMaxVisibleSeconds)
        timer.setEventHandler { [weak self] in
            guard let self, self.currentCard == card else { return }
            Log.info("coach: scheda tolta dal limite di sicurezza, Claude non risponde da \(Int(Config.cardMaxVisibleSeconds)) secondi")
            self.currentCard = nil
            self.onCard?(nil)
        }
        timer.resume()
        hideTimer = timer
    }

    private func startTick() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Config.coachTickSeconds, repeating: Config.coachTickSeconds)
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        tickTimer = timer
    }
}
