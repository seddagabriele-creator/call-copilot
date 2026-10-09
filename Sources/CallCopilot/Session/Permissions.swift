import AVFoundation
import CoreGraphics
import Speech

/// I tre permessi che servono: microfono, riconoscimento vocale, registrazione schermo
/// (quest'ultimo per l'audio di sistema via ScreenCaptureKit).
enum Permissions {
    static func request() async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw CopilotError.microphoneDenied
        }

        let speech = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speech == .authorized else {
            throw CopilotError.speechDenied
        }

        if !CGPreflightScreenCaptureAccess() {
            // Mostra la richiesta di sistema; il permesso vale dal prossimo avvio.
            CGRequestScreenCaptureAccess()
            throw CopilotError.screenCaptureDenied
        }
    }
}
