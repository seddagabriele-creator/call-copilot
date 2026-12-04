import AppKit

/// Icona nella barra dei menu: stato, brief, avvio/arresto, lingua, opzioni, uscita.
/// È l'unica interfaccia oltre all'overlay e alla finestra del brief; in chiamata non si tocca.
final class StatusBarController: NSObject {
    var onPrepareBrief: (() -> Void)?
    var onToggleTranscript: ((Bool) -> Void)?
    var onOpenDebrief: (() -> Void)?

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let session: ListeningSession
    private let stateItem: NSMenuItem
    private let warningItem: NSMenuItem
    private let helpItem: NSMenuItem
    private let coachItem: NSMenuItem
    private let briefItem: NSMenuItem
    private let debriefStatusItem: NSMenuItem
    private let debriefItem: NSMenuItem
    private let toggleItem: NSMenuItem
    private let pauseItem: NSMenuItem
    private let transcriptItem: NSMenuItem
    private let languageMenu = NSMenu()
    /// Lingua in uso durante l'ascolto (quella rilevata, in modalità automatica).
    private var languageLabel = ""
    private var sharingLabel = ""

    init(session: ListeningSession) {
        self.session = session
        stateItem = NSMenuItem(title: "Fermo", action: nil, keyEquivalent: "")
        warningItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        helpItem = NSMenuItem(title: "Come risolvere…", action: #selector(StatusBarController.openHelp), keyEquivalent: "")
        coachItem = NSMenuItem(title: "Claude: fermo", action: nil, keyEquivalent: "")
        briefItem = NSMenuItem(title: "Brief: nessuno", action: nil, keyEquivalent: "")
        debriefStatusItem = NSMenuItem(title: "Debrief: arriva da solo a fine chiamata", action: nil, keyEquivalent: "")
        debriefItem = NSMenuItem(title: "Apri l'ultimo debrief", action: #selector(StatusBarController.openDebrief), keyEquivalent: "d")
        toggleItem = NSMenuItem(title: "Avvia ascolto", action: #selector(StatusBarController.toggle), keyEquivalent: "")
        pauseItem = NSMenuItem(title: "Pausa ascolto", action: #selector(StatusBarController.togglePause), keyEquivalent: "")
        transcriptItem = NSMenuItem(title: "Trascrizione nell'overlay", action: #selector(StatusBarController.toggleTranscript), keyEquivalent: "")
        super.init()

        let prepareItem = NSMenuItem(title: "Prepara brief…", action: #selector(StatusBarController.prepareBrief), keyEquivalent: "b")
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
        for menuItem in [toggleItem, pauseItem, prepareItem, transcriptItem, folderItem, helpItem, debriefItem, quitItem] {
            menuItem.target = self
        }
        debriefStatusItem.isEnabled = false
        debriefItem.isEnabled = Debrief.loadLatest() != nil
        stateItem.isEnabled = false
        warningItem.isEnabled = false
        warningItem.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Avviso")
        setWarning(nil)
        coachItem.isEnabled = false
        briefItem.isEnabled = false
        transcriptItem.state = Settings.showTranscriptInOverlay ? .on : .off

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.items = [
            stateItem, warningItem, helpItem, coachItem, briefItem, debriefStatusItem,
            .separator(),
            toggleItem, pauseItem, prepareItem, debriefItem, languageItem, transcriptItem, folderItem,
            .separator(),
            quitItem,
        ]
        item.menu = menu
        render(state: .idle)
        refreshBrief()
    }

    func render(state: ListeningSession.State) {
        let symbol: String
        pauseItem.isHidden = true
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
            if !sharingLabel.isEmpty { stateItem.title += " · \(sharingLabel)" }
            toggleItem.title = "Ferma ascolto"
            toggleItem.isEnabled = true
            pauseItem.title = "Pausa ascolto"
            pauseItem.isHidden = false
        case .paused:
            symbol = "pause.circle.fill"
            stateItem.title = "In pausa"
            toggleItem.title = "Ferma ascolto"
            toggleItem.isEnabled = true
            pauseItem.title = "Riprendi ascolto"
            pauseItem.isHidden = false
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

    func setCoachStatus(_ status: String) {
        coachItem.title = status
    }

    /// Avviso sotto lo stato (es. "Solo microfono: …") con il link alle istruzioni; nil lo toglie.
    func setWarning(_ warning: String?) {
        warningItem.title = warning ?? ""
        warningItem.isHidden = warning == nil
        helpItem.isHidden = warning == nil
    }

    /// Schermo condiviso: la scheda è nascosta e lo stato lo dice.
    func setSharing(_ sharing: Bool) {
        sharingLabel = sharing ? "scheda nascosta: stai condividendo lo schermo" : ""
        render(state: session.state)
    }

    /// La riga di stato ("Debrief: Opus sta scrivendo…", "Debrief delle 19:19 pronto");
    /// la voce "Apri l'ultimo debrief" si accende appena ce n'è uno.
    func setDebriefStatus(_ status: String, ready: Bool) {
        debriefStatusItem.title = status
        if ready { debriefItem.isEnabled = true }
    }

    func refreshBrief() {
        if let brief = Brief.loadCurrent() {
            let title = brief.title.isEmpty ? brief.kind.title : brief.title
            briefItem.title = "Brief: \(title) (\(Settings.languageName(for: brief.languageCode)))"
        } else {
            briefItem.title = "Brief: nessuno (solo trascrizione)"
        }
    }

    private func refreshLanguageMenu() {
        for menuItem in languageMenu.items {
            let code = menuItem.representedObject as? String
            menuItem.state = code == Settings.languageCode ? .on : .off
        }
    }

    @objc private func toggle() {
        if session.isActive {
            stopListening()
        } else {
            session.start()
        }
    }

    @objc private func togglePause() {
        if session.isPaused {
            session.resume()
        } else {
            session.pause()
        }
    }

    /// Ferma ascolto: se la chiamata è stata vera, chiede se scrivere il debrief.
    /// Una prova di venti secondi si chiude e basta.
    private func stopListening() {
        guard session.isDebriefWorthIt else {
            session.stop(debrief: false)
            return
        }
        let alert = NSAlert()
        if session.hasBrief {
            alert.messageText = "Vuoi il debrief di questa chiamata?"
            alert.informativeText = "Opus legge brief, trascrizione e schede e scrive il debrief: ci vuole circa un minuto. Quando è pronto si apre da solo; lo ritrovi con Apri l'ultimo debrief (⌘D) e nella cartella dati."
        } else {
            alert.messageText = "Vuoi il resoconto di questa chiamata?"
            alert.informativeText = "Senza brief, Opus legge la trascrizione e scrive cosa è stato detto e deciso, cosa resta da fare e una bozza di follow-up; ci vuole circa un minuto. Quando è pronto si apre da solo; lo ritrovi con Apri l'ultimo debrief (⌘D) e nella cartella dati."
        }
        alert.addButton(withTitle: "Sì, scrivilo")
        alert.addButton(withTitle: "No, ferma e basta")
        NSApp.activate(ignoringOtherApps: true)
        let wantsDebrief = alert.runModal() == .alertFirstButtonReturn
        session.stop(debrief: wantsDebrief)
    }

    @objc private func prepareBrief() {
        onPrepareBrief?()
    }

    @objc private func toggleTranscript() {
        let show = !Settings.showTranscriptInOverlay
        Settings.showTranscriptInOverlay = show
        transcriptItem.state = show ? .on : .off
        onToggleTranscript?(show)
    }

    /// Cambia la lingua predefinita; se l'ascolto è in corso riparte con la lingua nuova.
    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String, code != Settings.languageCode else { return }
        Settings.languageCode = code
        refreshLanguageMenu()
        Log.info("Lingua predefinita: \(Settings.languageName(for: code))")
        if session.isActive {
            session.stop(debrief: false)
            session.start()
        }
    }

    @objc private func openDebrief() {
        onOpenDebrief?()
    }

    @objc private func openHelp() {
        NSWorkspace.shared.open(Config.helpURL)
    }

    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: Config.dataDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Config.dataDirectory)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
