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

    private let claude: ClaudeSession
    private let queue = DispatchQueue(label: "it.callcopilot.coach")
    private let startedAt = Date()
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private var deltaLines: [String] = []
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

    init(claude: ClaudeSession) {
        self.claude = claude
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
            self.deltaLines.append("[\(self.timeFormatter.string(from: utterance.start))] \(utterance.speaker.label): \(utterance.text)")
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
        var lines = deltaLines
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
        deltaLines = []
        onStatus?("Claude: \(event.label)…")
        Log.info("coach → \(event.label) (\(message.count) caratteri)")
        Task {
            do {
                let reply = try await self.claude.send(message)
                self.queue.async { self.handle(reply: reply) }
            } catch {
                self.queue.async {
                    Log.error("coach: \(error.localizedDescription)")
                    self.onStatus?("Claude: \(error.localizedDescription)")
                    self.finishTurn()
                }
            }
        }
    }

    private func handle(reply: String) {
        let seconds = String(format: "%.1f", claude.lastTurnSeconds)
        guard let parsed = CoachReply.parse(reply) else {
            Log.error("coach: risposta non valida: \(reply.prefix(300))")
            onStatus?("Claude: risposta non valida")
            finishTurn()
            return
        }
        onStatus?("Claude: pronto (\(seconds) s)")
        switch parsed {
        case .none(let reason, let done):
            covered.formUnion(done)
            Log.info("coach ← none (\(reason)) \(seconds)s")
        case .clear(let done):
            covered.formUnion(done)
            Log.info("coach ← clear \(seconds)s")
            show(nil)
        case .card(let card):
            covered.formUnion(card.done)
            Log.info("coach ← \(card.kind.rawValue): \(card.summary) (\(card.reason)) \(seconds)s")
            consider(card)
        }
        finishTurn()
    }

    private func finishTurn() {
        inFlight = false
        if let next = pendingEvent {
            pendingEvent = nil
            send(next)
        }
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
    /// se Claude non risponde più. Prima che l'altra parte parli non c'è: la scheda di
    /// apertura deve restare finché la chiamata non comincia.
    private func armHideTimer(for card: Card) {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Config.cardMaxVisibleSeconds)
        timer.setEventHandler { [weak self] in
            guard let self, self.currentCard == card else { return }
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
