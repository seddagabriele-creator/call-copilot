import AppKit
import AVFoundation
import ScreenCaptureKit

/// Audio di sistema = le voci degli altri partecipanti (Meet, telefono, qualsiasi app).
/// Passa da ScreenCaptureKit con il flusso video ridotto al minimo: ci serve solo l'audio.
///
/// Il flusso è legato a uno schermo: se quello schermo sparisce (monitor scollegato,
/// stop, risveglio) macOS lo interrompe. Qui riparte da solo, senza toccare
/// trascrizione, brief e coach: dopo un errore del flusso, quando cambiano gli schermi
/// e quando i campioni smettono di arrivare senza avviso.
final class SystemAudioCapture: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    /// Il flusso è ripartito: c'è stato un buco nell'audio, chi riconosce apre una richiesta nuova.
    var onRestart: (() -> Void)?
    /// Avviso per il menu quando il flusso non riparte subito; nil quando rientra.
    var onWarning: ((String?) -> Void)?

    /// Coda dei campioni e di tutto lo stato qui sotto.
    private let queue = DispatchQueue(label: "it.callcopilot.systemaudio")
    private var stream: SCStream?
    private var displayID: CGDirectDisplayID?
    private var running = false
    private var restarting = false
    private var lastSample = Date()
    /// Ripartenze di fila decise dal controllo dei campioni, senza che ne sia arrivato uno.
    private var idleRestarts = 0
    private var watchdog: DispatchSourceTimer?
    private var screenChangeCheck: DispatchWorkItem?
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    /// Vero se ScreenCaptureKit ha rifiutato perché manca (o non vale) il permesso
    /// Registrazione schermo.
    static func isPermissionError(_ error: Error) -> Bool {
        (error as? SCStreamError)?.code == .userDeclined
    }

    func start() async throws {
        let (stream, display) = try await openStream()
        queue.sync {
            self.stream = stream
            displayID = display
            running = true
            restarting = false
            lastSample = Date()
            idleRestarts = 0
        }
        Log.info("Audio di sistema attivo: \(Config.systemAudioSampleRate) Hz")
        observeScreens()
        startWatchdog()
    }

    func stop() {
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
        let stream = queue.sync { () -> SCStream? in
            running = false
            watchdog?.cancel()
            watchdog = nil
            screenChangeCheck?.cancel()
            screenChangeCheck = nil
            defer { self.stream = nil }
            return self.stream
        }
        guard let stream else { return }
        Task { try? await stream.stopCapture() }
    }

    /// Apre un flusso nuovo sullo schermo che c'è adesso: l'elenco si rilegge ogni volta,
    /// perché lo schermo di prima può non esistere più.
    private func openStream() async throws -> (SCStream, CGDirectDisplayID) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first else { throw CopilotError.noDisplay }

        let configuration = SCStreamConfiguration()
        configuration.capturesAudio = true
        configuration.excludesCurrentProcessAudio = true
        configuration.sampleRate = Config.systemAudioSampleRate
        configuration.channelCount = Config.systemAudioChannels
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.showsCursor = false

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        return (stream, display.displayID)
    }

    // MARK: Ripartenza

    /// Da chiamare sulla coda. Chiude il flusso di prima e ne apre uno nuovo, riprovando
    /// finché l'ascolto è attivo: una ripartenza alla volta.
    private func restart(reason: String) {
        guard running, !restarting else { return }
        restarting = true
        let old = stream
        stream = nil
        Task { [weak self] in
            try? await old?.stopCapture()
            await self?.restartLoop(reason: reason)
        }
    }

    private func restartLoop(reason: String) async {
        var attempt = 0
        var warned = false
        while queue.sync(execute: { running }) {
            attempt += 1
            do {
                let (stream, display) = try await openStream()
                let adopted = queue.sync { () -> Bool in
                    guard running else { return false }
                    self.stream = stream
                    displayID = display
                    lastSample = Date()
                    restarting = false
                    return true
                }
                guard adopted else {
                    try? await stream.stopCapture()
                    return
                }
                Log.info("Audio di sistema ripartito (\(reason), tentativo \(attempt))")
                if warned { onWarning?(nil) }
                onRestart?()
                return
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                // I primi tentativi nel log uno per uno, poi uno ogni tanto: può durare minuti.
                if attempt <= Config.systemAudioRestartWarnAfterAttempts
                    || attempt % Config.systemAudioRestartLogEveryAttempts == 0 {
                    Log.error("Audio di sistema non ripartito (\(reason), tentativo \(attempt)): \(message)")
                }
                if attempt == Config.systemAudioRestartWarnAfterAttempts {
                    warned = true
                    let hint = SystemAudioCapture.isPermissionError(error)
                        ? "consenti Registrazione schermo, poi Esci e riapri"
                        : "riprovo da solo"
                    onWarning?("Audio \(Config.otherSpeakerLabel) fermo: \(hint)")
                }
                let delay = min(
                    Config.systemAudioRestartFirstDelaySeconds * pow(2, Double(attempt - 1)),
                    Config.systemAudioRestartMaxDelaySeconds
                )
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        queue.sync { restarting = false }
    }

    /// Se i campioni smettono di arrivare senza che macOS dica niente, il flusso è morto.
    /// ScreenCaptureKit manda campioni anche nel silenzio; se dopo qualche ripartenza
    /// non ne arriva comunque nessuno, si smette di insistere finché non tornano.
    private func startWatchdog() {
        let watchdog = DispatchSource.makeTimerSource(queue: queue)
        watchdog.schedule(
            deadline: .now() + Config.systemAudioWatchdogSeconds,
            repeating: Config.systemAudioWatchdogSeconds
        )
        watchdog.setEventHandler { [weak self] in
            guard let self, self.running, !self.restarting,
                  Date().timeIntervalSince(self.lastSample) > Config.systemAudioWatchdogSeconds,
                  self.idleRestarts < Config.systemAudioMaxIdleRestarts else { return }
            self.idleRestarts += 1
            self.restart(reason: "nessun campione da \(Int(Config.systemAudioWatchdogSeconds)) secondi")
        }
        queue.sync {
            guard running else { return }
            self.watchdog = watchdog
            watchdog.resume()
        }
    }

    /// Monitor collegato o scollegato, risoluzione cambiata, risveglio: quando gli
    /// schermi si sono assestati si controlla il flusso, senza aspettare l'errore.
    private func observeScreens() {
        let handler: (Notification) -> Void = { [weak self] _ in
            self?.queue.async { self?.scheduleScreenChangeCheck() }
        }
        let app = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        observers = [
            (app, app.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: nil, using: handler)),
            (workspace, workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil, using: handler)),
            (workspace, workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: nil, using: handler)),
        ]
    }

    /// Le notifiche arrivano a raffica: si controlla una volta sola, a schermi fermi.
    private func scheduleScreenChangeCheck() {
        guard running else { return }
        screenChangeCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in self?.checkAfterScreenChange() }
        screenChangeCheck = check
        queue.asyncAfter(deadline: .now() + Config.systemAudioScreenChangeSettleSeconds, execute: check)
    }

    /// Si riparte solo se serve: lo schermo del flusso non c'è più, o i campioni si sono
    /// fermati. Se il flusso è vivo non lo si tocca, per non aprire un buco nell'audio.
    private func checkAfterScreenChange() {
        guard running, !restarting else { return }
        let captured = displayID
        Task { [weak self] in
            let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            let displayPresent = content?.displays.contains { $0.displayID == captured } ?? false
            guard let self else { return }
            self.queue.async {
                let flowing = Date().timeIntervalSince(self.lastSample) < Config.systemAudioFlowingSeconds
                if displayPresent, flowing { return }
                self.restart(reason: displayPresent ? "schermi cambiati, campioni fermi" : "lo schermo del flusso non c'è più")
            }
        }
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // Qualsiasi campione, anche video, dice che il flusso è vivo.
        lastSample = Date()
        idleRestarts = 0
        guard type == .audio, let buffer = sampleBuffer.makePCMBuffer() else { return }
        onBuffer?(buffer)
    }

    // MARK: SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async {
            // Un flusso già sostituito o fermato da noi non conta.
            guard self.running, stream === self.stream else { return }
            Log.error("Audio di sistema interrotto: \(error.localizedDescription)")
            self.restart(reason: "flusso interrotto")
        }
    }
}
