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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("1. Da dove arriva il brief").font(.headline)
                Picker("", selection: $model.source) {
                    ForEach(BriefSource.allCases) { source in
                        Text(source.title).tag(source)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if model.source == .generate {
                    Text("Racconta la chiamata: con chi parli, cosa vuoi ottenere, cosa sai già. Numeri e risultati concreti valgono oro. Poi allega CV, annuncio o note.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    editor(text: $model.story, placeholder: "Es. colloquio per Account Manager in X, in inglese, primo colloquio con l'hiring manager…", minHeight: 120)
                    HStack {
                        Button("Allega file…") { model.addAttachments() }
                        ForEach(model.attachments, id: \.self) { url in
                            Text(url.lastPathComponent).font(.caption).lineLimit(1)
                        }
                        Spacer()
                        if !model.attachments.isEmpty {
                            Button("Togli allegati") { model.attachments = [] }
                        }
                    }
                    HStack {
                        Button(model.working ? "Sto scrivendo…" : "Scrivi il brief con Claude (Opus)") { model.prepare() }
                            .disabled(model.working || model.story.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if model.working {
                            ProgressView().controlSize(.small)
                        }
                        Spacer()
                    }
                } else {
                    Text("Hai scritto il brief in una chat (Claude, ChatGPT, Gemini…)? Incollalo qui sotto così com'è.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Text("2. Il brief").font(.headline)
                editor(text: $model.result, placeholder: model.source == .paste ? "Incolla qui il brief." : "Qui comparirà il brief scritto da Claude. Puoi correggerlo prima di salvare.", minHeight: 260, monospaced: true)

                Text("3. Tipo e lingua della chiamata").font(.headline)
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

                HStack {
                    Button("Salva e usa nella prossima chiamata") { model.save() }
                        .keyboardShortcut("s", modifiers: .command)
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
        }
        .frame(minWidth: 680, minHeight: 640)
    }

    private func editor(text: Binding<String>, placeholder: String, minHeight: CGFloat, monospaced: Bool = false) -> some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: text)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .frame(minHeight: minHeight)
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(monospaced ? .system(.body, design: .monospaced) : .body)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
    }
}

/// La finestra del brief: l'unica interfaccia prima della chiamata.
@MainActor
final class BriefWindowController {
    let model = BriefModel()
    private let window: NSWindow

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 760),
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
