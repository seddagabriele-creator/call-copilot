import AppKit
import SwiftUI

@MainActor
final class BriefModel: ObservableObject {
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
        status = "Opus sta preparando il brief: di solito un minuto, anche due con gli allegati."
        let kind = self.kind
        let languageCode = self.languageCode
        let attachments = self.attachments
        Task {
            do {
                let body = try await BriefBuilder.build(kind: kind, languageCode: languageCode, story: story, attachments: attachments)
                self.result = body
                self.status = "Brief pronto: leggilo, correggilo, poi salva. Se Claude ha fatto domande, aggiungi le risposte al racconto e riprova."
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
        VStack(alignment: .leading, spacing: 12) {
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

            Text("Racconta la chiamata: con chi parli, cosa vuoi ottenere, cosa sai già. Numeri e risultati concreti valgono oro.")
                .font(.caption)
                .foregroundColor(.secondary)
            TextEditor(text: $model.story)
                .font(.body)
                .frame(minHeight: 140)

            HStack {
                Button("Allega file (CV, annuncio, note)…") { model.addAttachments() }
                ForEach(model.attachments, id: \.self) { url in
                    Text(url.lastPathComponent).font(.caption).lineLimit(1)
                }
                Spacer()
                if !model.attachments.isEmpty {
                    Button("Togli allegati") { model.attachments = [] }
                }
            }

            HStack {
                Button(model.working ? "Sto preparando…" : "Prepara il brief con Claude") { model.prepare() }
                    .disabled(model.working || model.story.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if model.working {
                    ProgressView().controlSize(.small)
                }
                Spacer()
            }

            Text("Brief (modificabile)").font(.headline)
            TextEditor(text: $model.result)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 220)

            HStack {
                Button("Salva e usa nella prossima chiamata") { model.save() }
                    .disabled(model.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
                if !model.currentTitle.isEmpty {
                    Text("Brief attivo: \(model.currentTitle)").font(.caption).lineLimit(1)
                    Button("Rimuovi") { model.clearCurrent() }
                }
            }

            Text(model.status)
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(minWidth: 680, minHeight: 720)
    }
}

/// La finestra del brief: l'unica interfaccia prima della chiamata.
@MainActor
final class BriefWindowController {
    let model = BriefModel()
    private let window: NSWindow

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 780),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Brief della chiamata"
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
