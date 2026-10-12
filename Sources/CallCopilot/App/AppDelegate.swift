import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let session = ListeningSession()
    private var overlay: OverlayPanel?
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let overlay = OverlayPanel()
        self.overlay = overlay
        statusBar = StatusBarController(session: session)

        session.onPartial = { [weak overlay] speaker, text in
            DispatchQueue.main.async { overlay?.update(speaker: speaker, text: text) }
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
}
