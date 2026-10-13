import AVFoundation

/// Microfono = la voce dell'utente.
final class MicCapture: AudioSource {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?

    private let engine = AVAudioEngine()

    func start() async throws {
        let input = engine.inputNode
        if Config.micEchoCancellation {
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
        // dispositivi) il microfono arriva con più canali e ogni richiesta fallisce
        // subito ("No speech detected"). Si chiede al motore audio un canale solo, alla
        // frequenza nativa: cambiare la frequenza qui non è permesso.
        guard let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: native.sampleRate, channels: 1, interleaved: false) else {
            throw CopilotError.noMicrophone
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: mono) { [weak self] buffer, _ in
            self?.onBuffer?(buffer)
        }
        engine.prepare()
        try engine.start()
        let device = AVCaptureDevice.default(for: .audio)?.localizedName ?? "dispositivo sconosciuto"
        Log.info("Microfono attivo: \(device), \(Int(native.sampleRate)) Hz, \(native.channelCount) canali → mono")
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}
