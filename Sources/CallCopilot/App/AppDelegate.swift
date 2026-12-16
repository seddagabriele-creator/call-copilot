import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let session = ListeningSession()
    private var overlay: OverlayPanel?
    private var statusBar: StatusBarController?
    private var briefWindow: BriefWindowController?
    private var debriefWindow: DebriefWindowController?
    private let screenShare = ScreenShareWatch()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Theme.registerFonts()
        MainMenu.install()
        let overlay = OverlayPanel()
        self.overlay = overlay
        let statusBar = StatusBarController(session: session)
        self.statusBar = statusBar

        statusBar.onPrepareBrief = { [weak self] in self?.showBriefWindow() }
        statusBar.onToggleTranscript = { [weak overlay] show in overlay?.setShowTranscript(show) }
        statusBar.onOpenDebrief = { [weak self] in self?.showDebriefWindow() }
        screenShare.onChange = { [weak overlay, weak statusBar] sharing in
            overlay?.hiddenForSharing = sharing
            statusBar?.setSharing(sharing)
        }

        session.onPartial = { [weak overlay] speaker, text in
            DispatchQueue.main.async { overlay?.update(speaker: speaker, text: text) }
        }
        session.onCard = { [weak overlay] card in
            DispatchQueue.main.async { overlay?.update(card: card) }
        }
        session.onCoachTrouble = { [weak overlay] trouble in
            DispatchQueue.main.async { overlay?.update(notice: trouble) }
        }
        session.onCoachStatus = { [weak statusBar] status in
            DispatchQueue.main.async { statusBar?.setCoachStatus(status) }
        }
        session.onWarning = { [weak statusBar] warning in
            DispatchQueue.main.async { statusBar?.setWarning(warning) }
        }
        session.onDebriefStatus = { [weak statusBar] status in
            DispatchQueue.main.async { statusBar?.setDebriefStatus(status, ready: false) }
        }
        session.onDebriefReady = { [weak self] debrief in
            DispatchQueue.main.async {
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm"
                self?.statusBar?.setDebriefStatus("Debrief delle \(formatter.string(from: debrief.startedAt)) pronto", ready: true)
                self?.showDebriefWindow(debrief)
            }
        }
        session.onLanguageChange = { [weak self] name in
            DispatchQueue.main.async {
                guard let self else { return }
                self.statusBar?.setLanguageLabel(name)
                self.statusBar?.render(state: self.session.state)
            }
        }
        session.onStateChange = { [weak self] state in
            DispatchQueue.main.async {
                self?.statusBar?.render(state: state)
                switch state {
                case .listening:
                    self?.overlay?.present()
                    self?.screenShare.start()
                case .paused:
                    self?.overlay?.dismiss()
                default:
                    self?.overlay?.dismiss()
                    self?.screenShare.stop()
                }
            }
        }
        Log.info("Call Copilot avviato. Dati in \(Config.dataDirectory.path)")
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.stop(debrief: false)
    }

    @MainActor
    private func showBriefWindow() {
        if briefWindow == nil {
            let controller = BriefWindowController()
            controller.model.onChange = { [weak self] in self?.statusBar?.refreshBrief() }
            briefWindow = controller
        }
        briefWindow?.show()
    }

    /// Il debrief appena pronto si apre da solo; dal menu si riapre l'ultimo, anche
    /// dopo un riavvio dell'app.
    @MainActor
    private func showDebriefWindow(_ debrief: Debrief? = nil) {
        if debriefWindow == nil {
            debriefWindow = DebriefWindowController()
        }
        if let debrief {
            debriefWindow?.show(debrief)
        } else if debriefWindow?.model.debrief != nil {
            debriefWindow?.show()
        } else {
            debriefWindow?.show(Debrief.loadLatest())
        }
    }
}
