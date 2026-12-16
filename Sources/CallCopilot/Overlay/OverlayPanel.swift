import AppKit
import SwiftUI

/// Striscia sempre in primo piano sopra la webcam. Non prende il focus e non compare
/// nella condivisione schermo. L'altezza segue il contenuto: una scheda, o niente.
/// Con il mouse sopra lo sfondo sparisce, resta il testo, e i click arrivano a quello
/// che c'è dietro. Tenendo premuto ⌥ la scheda torna afferrabile: si trascina dove si
/// vuole, un doppio click la riporta al suo posto.
final class OverlayPanel: NSPanel {
    private let model = OverlayModel()
    private let hostingView: NSHostingView<OverlayView>
    /// Angolo in alto a sinistra scelto dall'utente trascinando; nil = sotto la webcam.
    private var customTopLeft: NSPoint?
    private var relayingOut = false
    private var mouseTimer: Timer?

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
        NotificationCenter.default.addObserver(self, selector: #selector(didMove), name: NSWindow.didMoveNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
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
        startMouseWatch()
    }

    func dismiss() {
        wantsToBeVisible = false
        model.card = nil
        model.hovering = false
        mouseTimer?.invalidate()
        mouseTimer = nil
        ignoresMouseEvents = true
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

    /// La finestra riceve i click solo con ⌥ premuto (vedi `updateMouse`): un click
    /// trascina la scheda, un doppio click la riporta sotto la webcam.
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            customTopLeft = nil
            relayout()
            return
        }
        performDrag(with: event)
    }

    private func startMouseWatch() {
        guard mouseTimer == nil else { return }
        let timer = Timer(timeInterval: Config.overlayMousePollSeconds, repeats: true) { [weak self] _ in
            self?.updateMouse()
        }
        RunLoop.main.add(timer, forMode: .common)
        mouseTimer = timer
    }

    /// Mouse sopra la scheda: sfondo via e click che passano a quello che c'è dietro.
    /// Con ⌥ premuto la scheda resta piena e prende i click, per spostarla.
    private func updateMouse() {
        let inside = isVisible && model.hasContent && frame.contains(NSEvent.mouseLocation)
        let grabbing = inside && NSEvent.modifierFlags.contains(.option)
        let hovering = inside && !grabbing
        if model.hovering != hovering { model.hovering = hovering }
        if ignoresMouseEvents == grabbing { ignoresMouseEvents = !grabbing }
    }

    @objc private func didMove() {
        guard !relayingOut else { return }
        customTopLeft = NSPoint(x: frame.minX, y: frame.maxY)
    }

    /// Schermi collegati o scollegati: la scheda torna sotto la webcam. Una posizione
    /// scelta a mano resta solo se è ancora dentro uno schermo.
    @objc private func screensChanged() {
        if let point = customTopLeft, !NSScreen.screens.contains(where: { $0.frame.contains(point) }) {
            customTopLeft = nil
        }
        relayout()
    }

    /// Lo schermo del Mac, quello con la webcam; con il portatile chiuso, il principale.
    private var webcamScreen: NSScreen? {
        let builtIn = NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
            return CGDisplayIsBuiltin(number.uint32Value) != 0
        }
        return builtIn ?? NSScreen.main ?? NSScreen.screens.first
    }

    /// In alto al centro dello schermo del Mac, cioè sotto la webcam, oppure dove
    /// l'utente l'ha trascinata; il bordo superiore resta fermo, l'altezza segue il contenuto.
    private func relayout() {
        guard let screen = webcamScreen else { return }
        relayingOut = true
        defer { relayingOut = false }
        let size = hostingView.fittingSize
        let height = max(size.height, Config.overlayHeight)
        let area = screen.visibleFrame
        let topLeft = customTopLeft ?? NSPoint(x: area.midX - Config.overlayWidth / 2, y: area.maxY - Config.overlayTopInset)
        let frame = NSRect(x: topLeft.x, y: topLeft.y - height, width: Config.overlayWidth, height: height)
        setFrame(frame, display: true)
        updateMouse()
    }
}
