import AppKit
import SwiftUI

/// Striscia sempre in primo piano sopra la webcam. Non prende il focus e non compare
/// nella condivisione schermo. L'altezza segue il contenuto: una scheda, o niente.
/// Con il mouse sopra lo sfondo sparisce e resta il testo, per leggere quello che c'è
/// dietro; si trascina dove si vuole, un doppio click la riporta al suo posto.
final class OverlayPanel: NSPanel {
    private let model = OverlayModel()
    private let hostingView: NSHostingView<OverlayView>
    private let container: HoverView
    /// Angolo in alto a sinistra scelto dall'utente trascinando; nil = sotto la webcam.
    private var customTopLeft: NSPoint?
    private var relayingOut = false

    init() {
        hostingView = NSHostingView(rootView: OverlayView(model: model))
        container = HoverView(model: model)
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
        contentView = container
        hostingView.frame = container.bounds
        hostingView.autoresizingMask = [.width, .height]
        container.addSubview(hostingView)
        NotificationCenter.default.addObserver(self, selector: #selector(didMove), name: NSWindow.didMoveNotification, object: self)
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
        model.hovering = false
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
        if card == nil { model.hovering = false }
        relayout()
    }

    func setShowTranscript(_ show: Bool) {
        model.showTranscript = show
        relayout()
    }

    // MARK: Mouse

    /// Un click trascina la scheda; un doppio click la riporta sotto la webcam.
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            customTopLeft = nil
            relayout()
            return
        }
        performDrag(with: event)
    }

    @objc private func didMove() {
        guard !relayingOut else { return }
        customTopLeft = NSPoint(x: frame.minX, y: frame.maxY)
    }

    /// In alto al centro dello schermo principale, cioè sotto la webcam, oppure dove
    /// l'utente l'ha trascinata; il bordo superiore resta fermo, l'altezza segue il contenuto.
    private func relayout() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        relayingOut = true
        defer { relayingOut = false }
        let size = hostingView.fittingSize
        let height = max(size.height, Config.overlayHeight)
        let area = screen.visibleFrame
        let topLeft = customTopLeft ?? NSPoint(x: area.midX - Config.overlayWidth / 2, y: area.maxY - Config.overlayTopInset)
        let frame = NSRect(x: topLeft.x, y: topLeft.y - height, width: Config.overlayWidth, height: height)
        setFrame(frame, display: true)
        // Vuota, la striscia non deve intercettare i click destinati a quello che c'è sotto.
        ignoresMouseEvents = !model.hasContent
        if !model.hasContent { model.hovering = false }
    }
}

/// Sente il mouse sopra la scheda e lo dice al modello. I click li lascia passare alla
/// finestra, che si fa trascinare.
private final class HoverView: NSView {
    private let model: OverlayModel

    init(model: OverlayModel) {
        self.model = model
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { model.hovering = true }
    override func mouseExited(with event: NSEvent) { model.hovering = false }
}
