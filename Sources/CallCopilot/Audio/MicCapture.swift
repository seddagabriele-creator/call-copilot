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
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CopilotError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            self?.onBuffer?(buffer)
        }
        engine.prepare()
        try engine.start()
        Log.info("Microfono attivo: \(Int(format.sampleRate)) Hz, \(format.channelCount) canali")
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}
