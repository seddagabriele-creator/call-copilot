import AVFoundation

/// Microfono = la voce dell'utente. Segue il dispositivo di ingresso di macOS: se cambia
/// (cuffie accese o spente), il motore audio si ferma da solo e qui riparte.
final class MicCapture: AudioSource {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    /// Il motore è ripartito su un altro dispositivo: il formato può essere cambiato,
    /// chi riconosce deve aprire una richiesta nuova.
    var onRestart: (() -> Void)?

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "it.callcopilot.mic")
    private var observer: NSObjectProtocol?
    private var watchdog: DispatchSourceTimer?
    private var running = false
    private var lastBuffer = Date()

    func start() async throws {
        try queue.sync {
            try startEngine()
            running = true
        }
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            self?.queue.async { self?.restartEngine(reason: "dispositivo cambiato") }
        }
        // Se i buffer smettono di arrivare senza avviso, il motore è morto: si riparte.
        let watchdog = DispatchSource.makeTimerSource(queue: queue)
        watchdog.schedule(deadline: .now() + Config.micWatchdogSeconds, repeating: Config.micWatchdogSeconds)
        watchdog.setEventHandler { [weak self] in
            guard let self, self.running,
                  Date().timeIntervalSince(self.lastBuffer) > Config.micWatchdogSeconds else { return }
            self.restartEngine(reason: "nessun audio da \(Int(Config.micWatchdogSeconds)) secondi")
        }
        watchdog.resume()
        self.watchdog = watchdog
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        watchdog?.cancel()
        watchdog = nil
        queue.sync {
            running = false
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
    }

    private func startEngine() throws {
        let input = engine.inputNode
        if Config.micEchoCancellation, !input.isVoiceProcessingEnabled {
            do {
                try input.setVoiceProcessingEnabled(true)
                Log.info("Cancellazione dell'eco attiva sul microfono")
            } catch {
                Log.info("Cancellazione dell'eco non disponibile: \(error.localizedDescription)")
            }
        }
        let native = input.outputFormat(forBus: 0)
        guard native.sampleRate > 0, native.channelCount > 0 else { throw CopilotError.noMicrophone }
        // Il riconoscitore vuole audio mono: con la cancellazione dell'eco (e con certi
        // dispositivi) il microfono arriva con più canali. Si chiede al motore un canale
        // solo, alla frequenza nativa: cambiare la frequenza qui non è permesso.
        guard let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: native.sampleRate, channels: 1, interleaved: false) else {
            throw CopilotError.noMicrophone
        }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 4096, format: mono) { [weak self] buffer, _ in
            guard let self else { return }
            self.lastBuffer = Date()
            self.onBuffer?(buffer)
        }
        engine.prepare()
        try engine.start()
        lastBuffer = Date()
        let device = AVCaptureDevice.default(for: .audio)?.localizedName ?? "dispositivo sconosciuto"
        Log.info("Microfono attivo: \(device), \(Int(native.sampleRate)) Hz, \(native.channelCount) canali → mono")
    }

    private func restartEngine(reason: String) {
        guard running else { return }
        engine.stop()
        do {
            try startEngine()
            Log.info("Microfono ripartito (\(reason))")
            onRestart?()
        } catch {
            Log.error("Microfono non ripartito (\(reason)): \(error.localizedDescription)")
        }
    }
}
