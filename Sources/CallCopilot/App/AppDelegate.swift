import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let session = ListeningSession()
    private var overlay: OverlayPanel?
    private var statusBar: StatusBarController?
    private var briefWindow: BriefWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let overlay = OverlayPanel()
        self.overlay = overlay
        let statusBar = StatusBarController(session: session)
        self.statusBar = statusBar

        statusBar.onPrepareBrief = { [weak self] in self?.showBriefWindow() }
        statusBar.onToggleTranscript = { [weak overlay] show in overlay?.setShowTranscript(show) }

        session.onPartial = { [weak overlay] speaker, text in
            DispatchQueue.main.async { overlay?.update(speaker: speaker, text: text) }
        }
        session.onCard = { [weak overlay] card in
            DispatchQueue.main.async { overlay?.update(card: card) }
        }
        session.onCoachStatus = { [weak statusBar] status in
            DispatchQueue.main.async { statusBar?.setCoachStatus(status) }
        }
        session.onWarning = { [weak statusBar] warning in
            DispatchQueue.main.async { statusBar?.setWarning(warning) }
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
                if case .listening = state {
                    self?.overlay?.present()
                } else {
                    self?.overlay?.dismiss()
                }
            }
        }
        Log.info("Call Copilot avviato. Dati in \(Config.dataDirectory.path)")
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.stop()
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
}
