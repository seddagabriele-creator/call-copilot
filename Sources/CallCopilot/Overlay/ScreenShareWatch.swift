import AppKit
import CoreGraphics

/// macOS non dà un modo pubblico per tenere una finestra fuori dalla condivisione dello
/// schermo intero: `sharingType = .none` basta per gli screenshot, non per Meet, Zoom o
/// Slack che usano ScreenCaptureKit (Apple: "no public APIs for preventing screen
/// capture"). Quindi si fa l'altra cosa: ci si accorge che lo schermo è condiviso e la
/// scheda sparisce. Il segnale sono le finestre che le app di chiamata mostrano mentre
/// condividono (la barra di Zoom, l'avviso di Chrome "sta condividendo lo schermo").
final class ScreenShareWatch {
    var onChange: ((Bool) -> Void)?
    private(set) var isSharing = false
    private var timer: DispatchSourceTimer?

    func start() {
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now() + 1, repeating: Config.screenShareCheckSeconds)
        timer.setEventHandler { [weak self] in self?.check() }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
        if isSharing {
            isSharing = false
            DispatchQueue.main.async { self.onChange?(false) }
        }
    }

    private func check() {
        let sharing = Self.detectSharing()
        guard sharing != isSharing else { return }
        isSharing = sharing
        Log.info(sharing ? "Condivisione schermo rilevata: scheda nascosta" : "Condivisione schermo finita: scheda di nuovo visibile")
        DispatchQueue.main.async { self.onChange?(sharing) }
    }

    /// Serve il permesso Registrazione schermo per leggere i titoli delle finestre altrui;
    /// l'app ce l'ha già per l'audio di sistema.
    static func detectSharing() -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for window in windows {
            let owner = (window[kCGWindowOwnerName as String] as? String ?? "").lowercased()
            let name = (window[kCGWindowName as String] as? String ?? "").lowercased()
            guard !name.isEmpty else { continue }
            for rule in Config.screenShareSignals where owner.contains(rule.owner) && rule.names.contains(where: { name.contains($0) }) {
                return true
            }
        }
        return false
    }
}
