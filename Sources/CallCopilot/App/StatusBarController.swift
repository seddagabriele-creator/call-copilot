import AppKit

/// Icona nella barra dei menu: avvia/ferma l'ascolto, apre la cartella dati, esce.
/// È l'unica interfaccia oltre all'overlay, e in chiamata non si tocca.
final class StatusBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let session: ListeningSession
    private let stateItem: NSMenuItem
    private let toggleItem: NSMenuItem

    init(session: ListeningSession) {
        self.session = session
        stateItem = NSMenuItem(title: "Fermo", action: nil, keyEquivalent: "")
        toggleItem = NSMenuItem(title: "Avvia ascolto", action: #selector(StatusBarController.toggle), keyEquivalent: "")
        super.init()

        let folderItem = NSMenuItem(title: "Apri cartella dati", action: #selector(StatusBarController.openFolder), keyEquivalent: "")
        let quitItem = NSMenuItem(title: "Esci", action: #selector(StatusBarController.quit), keyEquivalent: "q")
        for menuItem in [toggleItem, folderItem, quitItem] {
            menuItem.target = self
        }
        stateItem.isEnabled = false

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.items = [stateItem, .separator(), toggleItem, folderItem, .separator(), quitItem]
        item.menu = menu
        render(state: .idle)
    }

    func render(state: ListeningSession.State) {
        let symbol: String
        switch state {
        case .idle:
            symbol = "waveform"
            stateItem.title = "Fermo"
            toggleItem.title = "Avvia ascolto"
            toggleItem.isEnabled = true
        case .starting:
            symbol = "waveform"
            stateItem.title = "Avvio…"
            toggleItem.isEnabled = false
        case .listening:
            symbol = "waveform.circle.fill"
            stateItem.title = "In ascolto"
            toggleItem.title = "Ferma ascolto"
            toggleItem.isEnabled = true
        case .failed(let message):
            symbol = "exclamationmark.triangle"
            stateItem.title = message
            toggleItem.title = "Riprova"
            toggleItem.isEnabled = true
        }
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Call Copilot")
    }

    @objc private func toggle() {
        if session.isRunning {
            session.stop()
        } else {
            session.start()
        }
    }

    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: Config.dataDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Config.dataDirectory)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
