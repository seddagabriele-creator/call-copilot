import AppKit

/// Icona nella barra dei menu: avvia/ferma l'ascolto, sceglie la lingua, apre la
/// cartella dati, esce. È l'unica interfaccia oltre all'overlay, e in chiamata non si tocca.
final class StatusBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let session: ListeningSession
    private let stateItem: NSMenuItem
    private let toggleItem: NSMenuItem
    private let languageMenu = NSMenu()
    /// Lingua in uso durante l'ascolto (quella rilevata, in modalità automatica).
    private var languageLabel = ""

    init(session: ListeningSession) {
        self.session = session
        stateItem = NSMenuItem(title: "Fermo", action: nil, keyEquivalent: "")
        toggleItem = NSMenuItem(title: "Avvia ascolto", action: #selector(StatusBarController.toggle), keyEquivalent: "")
        super.init()

        let languageItem = NSMenuItem(title: "Lingua", action: nil, keyEquivalent: "")
        languageItem.submenu = languageMenu
        languageMenu.autoenablesItems = false
        for language in Settings.menuOptions {
            let menuItem = NSMenuItem(title: language.name, action: #selector(StatusBarController.selectLanguage(_:)), keyEquivalent: "")
            menuItem.representedObject = language.code
            menuItem.target = self
            languageMenu.addItem(menuItem)
        }
        refreshLanguageMenu()

        let folderItem = NSMenuItem(title: "Apri cartella dati", action: #selector(StatusBarController.openFolder), keyEquivalent: "")
        let quitItem = NSMenuItem(title: "Esci", action: #selector(StatusBarController.quit), keyEquivalent: "q")
        for menuItem in [toggleItem, folderItem, quitItem] {
            menuItem.target = self
        }
        stateItem.isEnabled = false

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.items = [stateItem, .separator(), toggleItem, languageItem, folderItem, .separator(), quitItem]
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
            stateItem.title = languageLabel.isEmpty ? "In ascolto" : "In ascolto (\(languageLabel))"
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

    func setLanguageLabel(_ label: String) {
        languageLabel = label
    }

    private func refreshLanguageMenu() {
        for menuItem in languageMenu.items {
            let code = menuItem.representedObject as? String
            menuItem.state = code == Settings.languageCode ? .on : .off
        }
    }

    @objc private func toggle() {
        if session.isRunning {
            session.stop()
        } else {
            session.start()
        }
    }

    /// Cambia lingua; se l'ascolto è in corso riparte con la lingua nuova.
    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String, code != Settings.languageCode else { return }
        Settings.languageCode = code
        refreshLanguageMenu()
        Log.info("Lingua: \(Settings.languageName(for: code))")
        if session.isRunning {
            session.stop()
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
