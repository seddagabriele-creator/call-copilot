import AppKit
import SwiftUI

/// Striscia sempre in primo piano sopra la webcam. Non prende il focus, non
/// intercetta il mouse, non compare nella condivisione schermo. L'altezza segue
/// il contenuto: una scheda con tre punti, o niente.
final class OverlayPanel: NSPanel {
    private let model = OverlayModel()
    private let hostingView: NSHostingView<OverlayView>

    init() {
        hostingView = NSHostingView(rootView: OverlayView(model: model))
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Config.overlayWidth, height: Config.overlayHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        sharingType = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = hostingView
        relayout()
    }

    /// Lo schermo è condiviso: la scheda non deve esserci, qualunque cosa succeda.
    var hiddenForSharing = false {
        didSet {
            if hiddenForSharing { orderOut(nil) } else if wantsToBeVisible { present() }
        }
    }
    private var wantsToBeVisible = false

    func present() {
        wantsToBeVisible = true
        guard !hiddenForSharing else { return }
        relayout()
        orderFrontRegardless()
    }

    func dismiss() {
        wantsToBeVisible = false
        model.card = nil
        orderOut(nil)
    }

    func update(speaker: Speaker, text: String) {
        switch speaker {
        case .me: model.me = text
        case .them: model.them = text
        }
        relayout()
    }

    func update(card: Card?) {
        model.card = card
        relayout()
    }

    func setShowTranscript(_ show: Bool) {
        model.showTranscript = show
        relayout()
    }

    /// In alto al centro dello schermo principale, cioè sotto la webcam; il bordo
    /// superiore resta fermo, l'altezza segue il contenuto.
    private func relayout() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = hostingView.fittingSize
        let height = max(size.height, Config.overlayHeight)
        let area = screen.visibleFrame
        let frame = NSRect(
            x: area.midX - Config.overlayWidth / 2,
            y: area.maxY - Config.overlayTopInset - height,
            width: Config.overlayWidth,
            height: height
        )
        setFrame(frame, display: true)
    }
}
