import AppKit
import SwiftUI

/// Da dove arriva il brief: incollato da una chat, oppure scritto da Claude
/// a partire dal racconto e dagli allegati.
enum BriefSource: String, CaseIterable, Identifiable {
    case paste, generate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .paste: return "Lo incollo io"
        case .generate: return "Lo scrive Claude"
        }
    }
}

@MainActor
final class BriefModel: ObservableObject {
    @Published var source: BriefSource = .paste
    @Published var kind: BriefKind = .colloquio
    @Published var languageCode: String = Settings.languageCode
    @Published var story = ""
    @Published var attachments: [URL] = []
    @Published var result = ""
    @Published var working = false
    @Published var status = ""
    @Published var currentTitle = ""

    /// Chiamato quando il brief corrente cambia (salvato o rimosso).
    var onChange: (() -> Void)?

    func refresh() {
        currentTitle = Brief.loadCurrent()?.title ?? ""
        if ClaudeCodeLocator.find() == nil {
            status = ClaudeError.notInstalled.errorDescription ?? ""
        }
    }

    func addAttachments() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "CV, annuncio, note, email: PDF, Word, testo."
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            let urls = panel.urls
            Task { @MainActor in
                self?.attachments.append(contentsOf: urls)
            }
        }
    }

    func prepare() {
        let story = self.story.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !story.isEmpty, !working else { return }
        working = true
        status = "Opus sta scrivendo il brief: di solito un minuto, anche due con gli allegati."
        let kind = self.kind
        let languageCode = self.languageCode
        let attachments = self.attachments
        Task {
            do {
                let body = try await BriefBuilder.build(kind: kind, languageCode: languageCode, story: story, attachments: attachments)
                self.result = body
                self.status = "Brief pronto qui sotto: leggilo, correggi le parentesi quadre, poi salva. Se Claude ha fatto domande, aggiungi le risposte al racconto e riprova."
            } catch {
                self.status = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            self.working = false
        }
    }

    func save() {
        let body = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        let brief = Brief(kind: kind, languageCode: languageCode, title: Brief.title(from: body), body: body)
        do {
            let url = try brief.save()
            currentTitle = brief.title
            status = "Salvato in \(url.lastPathComponent). È il brief della prossima chiamata."
            Log.info("Brief salvato: \(url.path)")
            onChange?()
        } catch {
            status = "Salvataggio fallito: \(error.localizedDescription)"
        }
    }

    func clearCurrent() {
        Brief.clearCurrent()
        currentTitle = ""
        status = "Nessun brief attivo: la prossima chiamata sarà solo trascritta."
        onChange?()
    }
}

struct BriefView: View {
    @ObservedObject var model: BriefModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                WindowHeader(label: "IL BRIEF", subtitle: "Quello che Claude tiene davanti durante la chiamata: punti, numeri, storie, frasi tue.")
                Spacer()
                if !model.currentTitle.isEmpty {
                    HStack(spacing: 8) {
                        chip("Attivo: \(model.currentTitle)")
                        Button("Rimuovi") { model.clearCurrent() }
                            .buttonStyle(PillButtonStyle(kind: .secondary))
                    }
                    .padding(.top, 6)
                }
            }
            .padding(.top, 40)
            .padding(.horizontal, 28)
            .padding(.bottom, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 12) {
                        StepTitle(number: "1", text: "Da dove arriva il brief")
                        HStack(spacing: 8) {
                            ForEach(BriefSource.allCases) { source in
                                Button(source.title) { model.source = source }
                                    .buttonStyle(PillButtonStyle(kind: model.source == source ? .primary : .secondary))
                            }
                        }
                        if model.source == .generate {
                            note("Racconta la chiamata: con chi parli, cosa vuoi ottenere, cosa sai già. Numeri e risultati concreti valgono oro. Poi allega CV, annuncio o note.")
                            BrandEditor(text: $model.story, placeholder: "Es. colloquio per Account Manager in X, in inglese, primo colloquio con l'hiring manager…", minHeight: 120)
                            HStack(spacing: 8) {
                                Button("Allega file…") { model.addAttachments() }
                                    .buttonStyle(PillButtonStyle(kind: .secondary))
                                ForEach(model.attachments, id: \.self) { url in
                                    chip(url.lastPathComponent)
                                }
                                Spacer()
                                if !model.attachments.isEmpty {
                                    Button("Togli allegati") { model.attachments = [] }
                                        .buttonStyle(PillButtonStyle(kind: .quiet))
                                }
                            }
                            HStack(spacing: 10) {
                                Button(model.working ? "Sto scrivendo…" : "Scrivi il brief con Claude") { model.prepare() }
                                    .buttonStyle(PillButtonStyle(kind: .primary))
                                    .disabled(model.working || model.story.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                if model.working {
                                    ProgressView().controlSize(.small)
                                }
                            }
                        } else {
                            note("Hai scritto il brief in una chat (Claude, ChatGPT, Gemini…)? Incollalo qui sotto così com'è.")
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        StepTitle(number: "2", text: "Il brief")
                        BrandEditor(
                            text: $model.result,
                            placeholder: model.source == .paste ? "Incolla qui il brief." : "Qui comparirà il brief scritto da Claude. Puoi correggerlo prima di salvare.",
                            minHeight: 260,
                            monospaced: true
                        )
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        StepTitle(number: "3", text: "Tipo e lingua della chiamata")
                        HStack(spacing: 16) {
                            Picker("Tipo", selection: $model.kind) {
                                ForEach(BriefKind.allCases) { kind in
                                    Text(kind.title).tag(kind)
                                }
                            }
                            Picker("Lingua", selection: $model.languageCode) {
                                ForEach(Settings.menuOptions) { option in
                                    Text(option.name).tag(option.code)
                                }
                            }
                        }
                        .font(Theme.body(13))
                        .foregroundColor(Theme.ink)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Button("Salva e usa nella prossima chiamata") { model.save() }
                            .buttonStyle(PillButtonStyle(kind: .primary))
                            .keyboardShortcut("s", modifiers: .command)
                            .disabled(model.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        note(model.status)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 28)
            }
        }
        .frame(minWidth: 720, minHeight: 680)
        .background(Theme.cream)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.body(12.5))
            .foregroundColor(Theme.ink.opacity(0.65))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(Theme.body(11.5, weight: .medium))
            .foregroundColor(Theme.ink)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.paper))
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1.5))
    }
}

/// La finestra del brief: l'unica interfaccia prima della chiamata.
@MainActor
final class BriefWindowController {
    let model = BriefModel()
    private let window: NSWindow

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 740, height: 780),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Brief della chiamata"
        WindowStyle.apply(to: window)
        window.contentView = NSHostingView(rootView: BriefView(model: model))
        window.isReleasedWhenClosed = false
        window.center()
    }

    func show() {
        model.refresh()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
