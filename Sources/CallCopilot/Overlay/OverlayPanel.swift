import AppKit
import SwiftUI

/// Striscia sempre in primo piano sopra la webcam. Non prende il focus, non
/// intercetta il mouse, non compare nella condivisione schermo.
final class OverlayPanel: NSPanel {
    private let model = OverlayModel()

    init() {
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
        contentView = NSHostingView(rootView: OverlayView(model: model))
        reposition()
    }

    func present() {
        reposition()
        orderFrontRegardless()
    }

    func dismiss() {
        orderOut(nil)
    }

    func update(speaker: Speaker, text: String) {
        switch speaker {
        case .me: model.me = text
        case .them: model.them = text
        }
    }

    /// In alto al centro dello schermo principale, cioè sotto la webcam.
    private func reposition() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        let origin = NSPoint(
            x: area.midX - Config.overlayWidth / 2,
            y: area.maxY - Config.overlayHeight - Config.overlayTopInset
        )
        setFrameOrigin(origin)
    }
}
