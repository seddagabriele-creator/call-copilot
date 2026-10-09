import SwiftUI

final class OverlayModel: ObservableObject {
    @Published var me = ""
    @Published var them = ""
}

/// Fase 1: le ultime parole di ciascuna voce, per verificare separazione e latenza.
/// In fase 2 diventa la striscia dei suggerimenti (docs/NUDGES.md).
struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row(label: Speaker.them.label, text: model.them, color: Color(red: 0.55, green: 0.85, blue: 1.0))
            row(label: Speaker.me.label, text: model.me, color: .white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(width: Config.overlayWidth, height: Config.overlayHeight, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.72)))
    }

    private func row(label: String, text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(color.opacity(0.7))
                .frame(width: 28, alignment: .leading)
            Text(text.isEmpty ? "…" : text)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(color)
                .lineLimit(1)
                .truncationMode(.head)
        }
    }
}
