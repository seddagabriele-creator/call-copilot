import AppKit
import CoreText
import SwiftUI

/// Lo stile di gabrielesedda.com: crema, arancione, inchiostro, un blu per l'altra
/// parte; Titan One per i titoli, il font di sistema per tutto il resto.
enum Theme {
    static let cream = Color(red: 0.957, green: 0.945, blue: 0.918)   // #f4f1ea
    static let orange = Color(red: 0.918, green: 0.298, blue: 0.165)  // #ea4c2a
    static let blue = Color(red: 0.176, green: 0.463, blue: 0.694)    // #2d76b1
    static let ink = Color(red: 0.106, green: 0.102, blue: 0.090)     // #1b1a17
    static let red = Color(red: 0.84, green: 0.15, blue: 0.24)
    /// Superfici sulla crema: carta un po' più chiara, e la riga sottile.
    static let paper = Color.white.opacity(0.6)
    static let line = Color(red: 0.106, green: 0.102, blue: 0.090).opacity(0.16)
    static let nsCream = NSColor(red: 0.957, green: 0.945, blue: 0.918, alpha: 1)

    private static let displayFontName = "TitanOne-Regular"

    /// Titoli: Titan One se è registrato, altrimenti il sistema tondo e nero.
    static func display(_ size: CGFloat) -> Font {
        if NSFont(name: displayFontName, size: size) != nil {
            return Font.custom(displayFontName, size: size)
        }
        return Font.system(size: size, weight: .black, design: .rounded)
    }

    static func heading(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .bold)
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.system(size: size, weight: weight)
    }

    /// Registra i font del bundle (Contents/Resources/fonts; Resources/fonts dal sorgente).
    static func registerFonts() {
        var folders: [URL] = []
        if let resources = Bundle.main.resourceURL {
            folders.append(resources.appendingPathComponent("fonts", isDirectory: true))
        }
        folders.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/fonts", isDirectory: true))
        for folder in folders {
            guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { continue }
            let fonts = files.filter { $0.pathExtension.lowercased() == "ttf" }
            for file in fonts {
                CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
            }
            if !fonts.isEmpty { return }
        }
    }
}

/// Finestre senza barra del titolo: il titolo lo mettiamo noi, nello stile del sito.
enum WindowStyle {
    static func apply(to window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.backgroundColor = Theme.nsCream
        window.isMovableByWindowBackground = true
    }
}

/// Bottoni a pillola come sul sito: pieno arancione, o bordo arancione.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(12, weight: .bold))
            .textCase(.uppercase)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(kind == .primary ? Theme.orange : Color.clear))
            .overlay(Capsule().stroke(kind == .quiet ? Color.clear : Theme.orange, lineWidth: 2))
            .foregroundColor(kind == .primary ? Theme.cream : Theme.orange)
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// "1  Da dove arriva il brief": numero in Titan One arancione, titolo in inchiostro.
struct StepTitle: View {
    let number: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(number).font(Theme.display(28)).foregroundColor(Theme.orange)
            Text(text).font(Theme.heading(17)).foregroundColor(Theme.ink)
        }
    }
}

/// Intestazione di finestra: etichetta in Titan One, titolo, sottotitolo.
struct WindowHeader: View {
    let label: String
    var title: String = ""
    var subtitle: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Theme.display(26)).foregroundColor(Theme.orange)
            if !title.isEmpty {
                Text(title).font(Theme.heading(16)).foregroundColor(Theme.ink).lineLimit(1)
            }
            if !subtitle.isEmpty {
                Text(subtitle).font(Theme.body(12)).foregroundColor(Theme.ink.opacity(0.6))
            }
        }
    }
}

/// Campo di testo multilinea nello stile del sito.
struct BrandEditor: View {
    @Binding var text: String
    let placeholder: String
    var minHeight: CGFloat = 120
    var monospaced = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(monospaced ? .system(size: 12.5, design: .monospaced) : Theme.body(13.5))
                .foregroundColor(Theme.ink)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: minHeight)
            if text.isEmpty {
                Text(placeholder)
                    .font(monospaced ? .system(size: 12.5, design: .monospaced) : Theme.body(13.5))
                    .foregroundColor(Theme.ink.opacity(0.4))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 16)
                    .allowsHitTesting(false)
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.paper))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 2))
    }
}
