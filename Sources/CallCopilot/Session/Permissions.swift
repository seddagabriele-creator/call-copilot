import AVFoundation
import CoreGraphics
import Speech

/// Microfono e riconoscimento vocale si chiedono prima di partire. La Registrazione
/// schermo (che su macOS copre l'audio di sistema) non si verifica a priori: il
/// "preflight" di macOS risponde male dopo gli aggiornamenti dell'app, quindi si
/// tenta la cattura vera e si guarda l'errore (vedi ListeningSession).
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
    }

    /// Solo per il log: cosa crede macOS del permesso Registrazione schermo.
    static func screenCapturePreflight() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Mostra la richiesta di sistema, se non è mai stata mostrata a questa app.
    static func requestScreenCapture() {
        CGRequestScreenCaptureAccess()
    }
}
