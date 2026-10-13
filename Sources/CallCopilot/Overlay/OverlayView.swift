import SwiftUI

final class OverlayModel: ObservableObject {
    @Published var card: Card?
    @Published var me = ""
    @Published var them = ""
    @Published var showTranscript = Settings.showTranscriptInOverlay
}

/// La scheda del coach sopra la webcam e, se attivo, le ultime battute di ciascuna voce.
struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    private var isEmpty: Bool { model.card == nil && !model.showTranscript }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let card = model.card {
                CardView(card: card)
            }
            if model.showTranscript {
                VStack(alignment: .leading, spacing: 3) {
                    row(label: Speaker.them.label, text: model.them, color: Color(red: 0.55, green: 0.85, blue: 1.0))
                    row(label: Speaker.me.label, text: model.me, color: .white)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: Config.overlayWidth, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.72)))
        .opacity(isEmpty ? 0 : 1)
    }

    private func row(label: String, text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(color.opacity(0.6))
                .frame(width: 34, alignment: .leading)
            Text(text.isEmpty ? "…" : text)
                .font(.system(size: 12, weight: .regular))
                .foregroundColor(color.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.head)
        }
    }
}

struct CardView: View {
    let card: Card

    /// Righe improvvisate (segnate "~" dal modello): tonde, corsive, color pesca.
    private let improvisedColor = Color(red: 1.0, green: 0.82, blue: 0.6)
    /// Il blocco LORO (cosa hanno chiesto) ha lo stesso azzurro della loro riga di trascrizione.
    private let themColor = Color(red: 0.55, green: 0.85, blue: 1.0)

    private var color: Color {
        switch card.kind {
        case .ricorda: return .white
        case .cambia: return Color(red: 1.0, green: 0.85, blue: 0.35)
        case .frase: return Color(red: 0.8, green: 0.65, blue: 1.0)
        case .attenzione: return Color(red: 1.0, green: 0.45, blue: 0.4)
        case .chiedi: return Color(red: 0.55, green: 0.85, blue: 1.0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !card.ask.isEmpty {
                Text(Speaker.them.label.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(themColor.opacity(0.8))
                ForEach(Array(card.ask.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(themColor.opacity(0.95))
                }
                Rectangle()
                    .fill(Color.white.opacity(0.15))
                    .frame(height: 1)
                    .padding(.vertical, 3)
            }
            Text("\(Speaker.me.label.uppercased()) · \(card.title.uppercased())")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(color.opacity(0.8))
            ForEach(Array(card.points.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 6) {
                    Text(line.improvised ? "~" : "•")
                    Text(line.text)
                }
                .font(font(for: line))
                .foregroundColor(line.improvised ? improvisedColor : color)
            }
            if let phrase = card.phrase {
                Text("“\(phrase.text)”")
                    .font(.system(size: 14, weight: .regular, design: phrase.improvised ? .rounded : .default).italic())
                    .foregroundColor((phrase.improvised ? improvisedColor : color).opacity(0.9))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func font(for line: Card.Line) -> Font {
        line.improvised
            ? Font.system(size: 14, weight: .medium, design: .rounded).italic()
            : Font.system(size: 14, weight: .medium)
    }
}
