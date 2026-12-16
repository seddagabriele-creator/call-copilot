import SwiftUI

final class OverlayModel: ObservableObject {
    @Published var card: Card?
    @Published var me = ""
    @Published var them = ""
    @Published var showTranscript = Settings.showTranscriptInOverlay
    /// Mouse sopra la scheda: sfondo via, resta il testo, i click passano sotto.
    @Published var hovering = false

    /// Claude non risponde: una riga piccola, così l'assenza di schede non è ambigua.
    @Published var notice: String?

    var hasContent: Bool { card != nil || showTranscript || notice != nil }
}

/// La scheda del coach sopra la webcam e, se attivo, le ultime battute di ciascuna voce.
/// Crema, inchiostro e arancione come il sito: si legge sopra qualunque finestra.
struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    private var isEmpty: Bool { !model.hasContent }
    private var border: Color { model.card?.kind == .attenzione ? Theme.red : Theme.orange }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let card = model.card {
                CardView(card: card)
            }
            if let notice = model.notice {
                Text(notice)
                    .font(Theme.body(11, weight: .bold))
                    .foregroundColor(Theme.red)
            }
            if model.showTranscript {
                VStack(alignment: .leading, spacing: 3) {
                    row(label: Speaker.them.label, text: model.them, color: Theme.blue)
                    row(label: Speaker.me.label, text: model.me, color: Theme.orange)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: Config.overlayWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.cream.opacity(model.hovering ? 0 : 0.97))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border.opacity(model.hovering ? 0 : 1), lineWidth: 2.5))
                .shadow(color: Color.black.opacity(model.hovering ? 0 : 0.22), radius: 16, y: 6)
        )
        .animation(.easeOut(duration: 0.15), value: model.hovering)
        .opacity(isEmpty ? 0 : 1)
        // Il mouse lo gestisce la finestra (trascinamento con ⌥, doppio click): SwiftUI non lo tocca.
        .allowsHitTesting(false)
    }

    private func row(label: String, text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(Theme.body(10, weight: .bold))
                .foregroundColor(color)
                .frame(width: 36, alignment: .leading)
            Text(text.isEmpty ? "…" : text)
                .font(Theme.body(12))
                .foregroundColor(Theme.ink.opacity(0.75))
                .lineLimit(1)
                .truncationMode(.head)
        }
    }
}

struct CardView: View {
    let card: Card

    private var accent: Color {
        switch card.kind {
        case .ricorda, .frase: return Theme.orange
        case .cambia, .chiedi: return Theme.blue
        case .attenzione: return Theme.red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !card.ask.isEmpty {
                label(Speaker.them.label, color: Theme.blue)
                ForEach(Array(card.ask.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(Theme.body(13.5, weight: .medium))
                        .foregroundColor(Theme.blue)
                }
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                    .padding(.vertical, 4)
            }
            label("\(Speaker.me.label) · \(card.title)", color: accent)
            ForEach(Array(card.points.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 7) {
                    Text(line.improvised ? "~" : "•").foregroundColor(accent)
                    styled(line.text, improvised: line.improvised, size: 14.5)
                }
                .font(line.improvised
                      ? Font.system(size: 14.5, weight: .medium, design: .rounded).italic()
                      : Theme.body(14.5, weight: .medium))
                .foregroundColor(line.improvised ? Theme.orange : Theme.ink)
            }
            if let phrase = card.phrase {
                styled("“\(phrase.text)”", improvised: phrase.improvised, size: 14)
                    .font(Font.system(size: 14, weight: .regular, design: phrase.improvised ? .rounded : .default).italic())
                    .foregroundColor(phrase.improvised ? Theme.orange : Theme.ink.opacity(0.85))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Le parole in **grassetto** del modello saltano all'occhio: più pesanti e nel
    /// colore della scheda, così il senso della riga si coglie prima di leggerla tutta.
    private func styled(_ text: String, improvised: Bool, size: CGFloat) -> Text {
        guard var attributed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else {
            return Text(text)
        }
        for run in attributed.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            attributed[run.range].font = Font.system(size: size + 1, weight: .heavy, design: improvised ? .rounded : .default)
            attributed[run.range].foregroundColor = improvised ? Theme.ink : accent
        }
        return Text(attributed)
    }

    private func label(_ text: String, color: Color) -> some View {
        Text(text.uppercased())
            .font(Theme.body(10, weight: .heavy))
            .tracking(1.2)
            .foregroundColor(color)
    }
}
