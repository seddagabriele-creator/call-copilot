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

    /// Copia tutto negli appunti e apre claude.ai: lì si incolla e si continua.
    func copyForClaude() {
        guard let debrief else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(debrief.promptForClaude, forType: .string)
        status = "Copiato negli appunti: su claude.ai incolla nella chat e invia."
        if let url = URL(string: "https://claude.ai/new") {
            NSWorkspace.shared.open(url)
        }
    }

    func openTranscript() {
        if let url = debrief?.transcriptURL { NSWorkspace.shared.open(url) }
    }

    func openFile() {
        if let url = debrief?.fileURL { NSWorkspace.shared.open(url) }
    }
}

struct DebriefView: View {
    @ObservedObject var model: DebriefModel

    var body: some View {
        VStack(spacing: 0) {
            if let debrief = model.debrief {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(debrief.title).font(.headline).lineLimit(1)
                        Text("\(debrief.durationMinutes) minuti · \(debrief.fileURL.lastPathComponent)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Trascrizione") { model.openTranscript() }
                    Button("Apri il file") { model.openFile() }
                    Button("Continua su claude.ai") { model.copyForClaude() }
                }
                .padding(16)
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            MarkdownText(text: debrief.text)
                            if !model.messages.isEmpty {
                                Divider().padding(.vertical, 8)
                                ForEach(model.messages) { message in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(message.mine ? "Tu" : "Claude")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        if message.mine {
                                            Text(message.text)
                                        } else {
                                            MarkdownText(text: message.text)
                                        }
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(message.mine ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08))
                                    )
                                    .id(message.id)
                                }
                            }
                        }
                        .padding(16)
                    }
                    .onChange(of: model.messages.count) { _, _ in
                        if let last = model.messages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField("Chiedi a Claude su questa chiamata…", text: $model.question)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { model.ask() }
                        Button(model.working ? "Rispondo…" : "Chiedi") { model.ask() }
                            .disabled(model.working || model.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if model.working {
                            ProgressView().controlSize(.small)
                        }
                    }
                    Text(model.status)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            } else {
                Text("Nessun debrief ancora: arriva da solo a fine chiamata, se la chiamata è durata almeno un paio di minuti.")
                    .foregroundColor(.secondary)
                    .padding(40)
            }
        }
        .frame(minWidth: 720, minHeight: 640)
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
    }

    @ViewBuilder
    private func render(_ raw: String) -> some View {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty {
            Spacer().frame(height: 4)
        } else if line.hasPrefix("### ") {
            inline(String(line.dropFirst(4))).font(.headline).padding(.top, 6)
        } else if line.hasPrefix("## ") {
            inline(String(line.dropFirst(3))).font(.title3.bold()).padding(.top, 10)
        } else if line.hasPrefix("# ") {
            inline(String(line.dropFirst(2))).font(.title2.bold()).padding(.top, 12)
        } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 6) {
                Text("•")
                inline(String(line.dropFirst(2)))
            }
            .padding(.leading, 8)
        } else if let range = line.range(of: #"^\d+[.)] "#, options: .regularExpression) {
            HStack(alignment: .top, spacing: 6) {
                Text(String(line[range]).trimmingCharacters(in: .whitespaces))
                inline(String(line[range.upperBound...]))
            }
            .padding(.leading, 8)
        } else if line.hasPrefix("> ") {
            inline(String(line.dropFirst(2))).italic().foregroundColor(.secondary).padding(.leading, 8)
        } else {
            inline(line)
        }
    }

    private func inline(_ text: String) -> Text {
        if let attributed = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attributed)
        }
        return Text(text)
    }
}

@MainActor
final class DebriefWindowController {
    let model = DebriefModel()
    private let window: NSWindow

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 740),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Debrief"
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
