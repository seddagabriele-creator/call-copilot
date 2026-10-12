import AVFoundation
import ScreenCaptureKit

/// Audio di sistema = le voci degli altri partecipanti (Meet, telefono, qualsiasi app).
/// Passa da ScreenCaptureKit con il flusso video ridotto al minimo: ci serve solo l'audio.
final class SystemAudioCapture: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?

    private var stream: SCStream?
    private let queue = DispatchQueue(label: "it.callcopilot.systemaudio")

    /// Vero se ScreenCaptureKit ha rifiutato perché manca (o non vale) il permesso
    /// Registrazione schermo.
    static func isPermissionError(_ error: Error) -> Bool {
        (error as? SCStreamError)?.code == .userDeclined
    }

    func start() async throws {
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
        self.stream = stream
        Log.info("Audio di sistema attivo: \(Config.systemAudioSampleRate) Hz")
    }

    func stop() {
        guard let stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let buffer = sampleBuffer.makePCMBuffer() else { return }
        onBuffer?(buffer)
    }

    // MARK: SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        Log.error("Audio di sistema interrotto: \(error.localizedDescription)")
    }
}
