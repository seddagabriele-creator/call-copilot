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

    /// Cosa crede macOS del permesso Registrazione schermo per questo processo.
    static func screenCapturePreflight() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Mostra la richiesta di sistema, se non è mai stata mostrata a questa app.
    static func requestScreenCapture() {
        CGRequestScreenCaptureAccess()
    }

    /// Con la firma ad hoc ogni build è un'app diversa per macOS: dopo un aggiornamento
    /// l'interruttore in Impostazioni resta acceso ma vale per la build vecchia, e la
    /// nuova viene negata senza rimedio dall'interfaccia. Cancellare la voce vecchia
    /// (lo stesso `tccutil reset` che si farebbe nel Terminale) fa ricomparire la
    /// richiesta di sistema, che crea la voce giusta.
    static func resetScreenCaptureApproval() {
        let bundleID = Bundle.main.bundleIdentifier ?? "it.callcopilot.app"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "ScreenCapture", bundleID]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            Log.info("Permesso Registrazione schermo azzerato (tccutil, esito \(process.terminationStatus)): macOS lo chiederà di nuovo")
        } catch {
            Log.error("tccutil non eseguibile: \(error.localizedDescription)")
        }
    }
}
