import AppKit
import SwiftUI

/// La finestra del dopo-chiamata: il debrief impaginato, e sotto una casella per fare
/// domande a Claude con brief, trascrizione e debrief già davanti.
@MainActor
final class DebriefModel: ObservableObject {
    struct Message: Identifiable {
        let id = UUID()
        let mine: Bool
        let text: String
    }

    @Published var debrief: Debrief?
    @Published var messages: [Message] = []
    @Published var question = ""
    @Published var working = false
    @Published var status = ""

    private var session: ClaudeSession?

    func load(_ debrief: Debrief) {
        self.debrief = debrief
        messages = []
        question = ""
        status = "Chiedi quello che vuoi su questa chiamata: Claude ha davanti brief, trascrizione e debrief."
        session?.close()
        session = nil
    }

    func ask() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !working, let debrief else { return }
        working = true
        question = ""
        messages.append(Message(mine: true, text: text))
        Task {
            do {
                let session = try self.openSession(for: debrief)
                let answer = try await session.send(text)
                self.messages.append(Message(mine: false, text: answer))
                self.status = ""
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.messages.append(Message(mine: false, text: "Errore: \(message)"))
            }
            self.working = false
        }
    }

    /// Una sessione Claude Code (Opus) per debrief, aperta alla prima domanda.
    private func openSession(for debrief: Debrief) throws -> ClaudeSession {
        if let session { return session }
        guard let prompt = Resources.prompt("debrief-chat") else {
            throw ClaudeError.failed("prompt della chat non trovato nell'app")
        }
        let system = prompt.replacingOccurrences(of: "{{NOME}}", with: Settings.userName) + "\n\n" + debrief.materials
        let session = try ClaudeSession(systemPrompt: system, model: Config.claudeBriefModel, turnTimeout: Config.claudeChatTimeoutSeconds)
        self.session = session
        return session
    }

    /// Apre claude.ai con il messaggio già scritto, mostra nel Finder il file con tutto
    /// il materiale da trascinare nella chat, e lo mette anche negli appunti.
    func openInClaude() {
        guard let debrief else { return }
        do {
            try debrief.writeMaterialsFile()
        } catch {
            status = "Non riesco a scrivere il file del materiale: \(error.localizedDescription)"
            return
        }
        // claude.ai dal link accetta solo il testo del messaggio, non allegati: il messaggio
        // arriva già scritto, il materiale è negli appunti e si incolla con ⌘V (un testo
        // lungo la chat lo mostra come allegato). Il file resta, per chi preferisce trascinarlo.
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("# Chiamata: \(debrief.title)\n\n" + debrief.materials, forType: .string)
        var components = URLComponents(string: "https://claude.ai/new")
        components?.queryItems = [URLQueryItem(name: "q", value: Debrief.claudeOpening)]
        if let url = components?.url {
            NSWorkspace.shared.open(url)
        }
        status = "Su claude.ai il messaggio è già scritto. Premi ⌘V nella chat per incollare brief, trascrizione, schede e debrief (sono già negli appunti), poi invia."
    }

    func openTranscript() {
        if let url = debrief?.transcriptURL { NSWorkspace.shared.open(url) }
    }

    func revealFile() {
        if let url = debrief?.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
}

struct DebriefView: View {
    @ObservedObject var model: DebriefModel

    var body: some View {
        VStack(spacing: 0) {
            if let debrief = model.debrief {
                VStack(alignment: .leading, spacing: 14) {
                    WindowHeader(label: "DEBRIEF", title: debrief.title, subtitle: "\(debrief.durationMinutes) minuti · \(debrief.fileURL.lastPathComponent)")
                    HStack(spacing: 8) {
                        Button("Apri in Claude") { model.openInClaude() }
                            .buttonStyle(PillButtonStyle(kind: .primary))
                            .help("Apre claude.ai con il messaggio già scritto e mette negli appunti brief, trascrizione, schede e debrief: nella chat premi ⌘V e invia.")
                        Button("Trascrizione") { model.openTranscript() }
                            .buttonStyle(PillButtonStyle(kind: .secondary))
                            .help("Apre la trascrizione letterale della chiamata.")
                        Button("Mostra nel Finder") { model.revealFile() }
                            .buttonStyle(PillButtonStyle(kind: .secondary))
                            .help("Mostra il file di questo debrief nel Finder, accanto a trascrizione e materiale.")
                        Spacer()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 40)
                .padding(.horizontal, 28)
                .padding(.bottom, 16)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            MarkdownText(text: debrief.text)
                                .padding(22)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.paper))
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line, lineWidth: 2))
                            ForEach(model.messages) { message in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(message.mine ? "TU" : "CLAUDE")
                                        .font(Theme.body(10, weight: .heavy))
                                        .tracking(1.2)
                                        .foregroundColor(message.mine ? Theme.orange : Theme.blue)
                                    if message.mine {
                                        Text(message.text).font(Theme.body(14)).foregroundColor(Theme.ink)
                                    } else {
                                        MarkdownText(text: message.text)
                                    }
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(message.mine ? Theme.orange.opacity(0.10) : Theme.paper))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(message.mine ? Theme.orange.opacity(0.35) : Theme.line, lineWidth: 1.5))
                                .id(message.id)
                            }
                        }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 20)
                    }
                    .onChange(of: model.messages.count) { _, _ in
                        if let last = model.messages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        TextField("Chiedi a Claude su questa chiamata…", text: $model.question)
                            .textFieldStyle(.plain)
                            .font(Theme.body(13.5))
                            .foregroundColor(Theme.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Theme.paper))
                            .overlay(Capsule().stroke(Theme.line, lineWidth: 2))
                            .onSubmit { model.ask() }
                        Button(model.working ? "Rispondo…" : "Chiedi") { model.ask() }
                            .buttonStyle(PillButtonStyle(kind: .primary))
                            .help("Claude risponde qui, con brief, trascrizione e debrief davanti.")
                            .disabled(model.working || model.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if model.working {
                            ProgressView().controlSize(.small)
                        }
                    }
                    Text(model.status)
                        .font(Theme.body(12))
                        .foregroundColor(Theme.ink.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 28)
                .padding(.top, 12)
                .padding(.bottom, 22)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    WindowHeader(label: "DEBRIEF")
                    Text("Arriva da solo a fine chiamata, se è durata almeno un paio di minuti e l'altra parte ha parlato.")
                        .font(Theme.body(13))
                        .foregroundColor(Theme.ink.opacity(0.65))
                }
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(minWidth: 760, minHeight: 680)
        .background(Theme.cream)
    }
}

/// Markdown quanto basta per leggere: titoli, elenchi, citazioni, grassetto e corsivo in riga.
struct MarkdownText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                render(line)
            }
        }
        .foregroundColor(Theme.ink)
    }

    @ViewBuilder
    private func render(_ raw: String) -> some View {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty {
            Spacer().frame(height: 4)
        } else if line.hasPrefix("### ") {
            inline(String(line.dropFirst(4))).font(Theme.heading(14.5)).padding(.top, 6)
        } else if line.hasPrefix("## ") {
            inline(String(line.dropFirst(3))).font(Theme.heading(17)).foregroundColor(Theme.orange).padding(.top, 10)
        } else if line.hasPrefix("# ") {
            inline(String(line.dropFirst(2))).font(Theme.heading(20)).foregroundColor(Theme.orange).padding(.top, 12)
        } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 7) {
                Text("•").foregroundColor(Theme.orange)
                inline(String(line.dropFirst(2)))
            }
            .padding(.leading, 8)
        } else if let range = line.range(of: #"^\d+[.)] "#, options: .regularExpression) {
            HStack(alignment: .top, spacing: 7) {
                Text(String(line[range]).trimmingCharacters(in: .whitespaces)).foregroundColor(Theme.orange)
                inline(String(line[range.upperBound...]))
            }
            .padding(.leading, 8)
        } else if line.hasPrefix("> ") {
            inline(String(line.dropFirst(2))).italic().foregroundColor(Theme.ink.opacity(0.65)).padding(.leading, 8)
        } else {
            inline(line)
        }
    }

    private func inline(_ text: String) -> Text {
        let base: Text
        if let attributed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            base = Text(attributed)
        } else {
            base = Text(text)
        }
        return base.font(Theme.body(14))
    }
}

@MainActor
final class DebriefWindowController {
    let model = DebriefModel()
    private let window: NSWindow

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 760),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Debrief"
        WindowStyle.apply(to: window)
        window.contentView = NSHostingView(rootView: DebriefView(model: model))
        window.isReleasedWhenClosed = false
        window.center()
    }

    func show(_ debrief: Debrief? = nil) {
        if let debrief {
            model.load(debrief)
            window.title = "Debrief · \(debrief.title)"
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
