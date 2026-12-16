import Foundation

enum ClaudeError: LocalizedError {
    case notInstalled
    case failed(String)
    case timeout
    case busy

    var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "Claude Code non trovato. Installalo (curl -fsSL https://claude.ai/install.sh | bash), poi apri il Terminale, scrivi `claude` e fai il login."
        case .failed(let message):
            return "Claude Code: \(message)"
        case .timeout:
            return "Claude Code non ha risposto in tempo."
        case .busy:
            return "Claude Code è ancora occupato con la richiesta precedente."
        }
    }
}

/// Una chiamata singola a Claude Code (brief, debrief): `claude -p` con il prompt su stdin.
enum ClaudeOneShot {
    static func run(systemPrompt: String, prompt: String, model: String, timeout: TimeInterval) async throws -> String {
        guard let binary = ClaudeCodeLocator.find() else { throw ClaudeError.notInstalled }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: binary)
                process.arguments = ["-p", "--model", model, "--output-format", "json", "--system-prompt", systemPrompt]
                process.environment = ClaudeCodeLocator.environment()
                let input = Pipe()
                let output = Pipe()
                let errors = Pipe()
                process.standardInput = input
                process.standardOutput = output
                process.standardError = errors
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: ClaudeError.failed(error.localizedDescription))
                    return
                }
                Log.info("claude -p (\(model)) avviato, \(prompt.count) caratteri in ingresso")
                if let data = prompt.data(using: .utf8) {
                    input.fileHandleForWriting.write(data)
                }
                try? input.fileHandleForWriting.close()

                let watchdog = DispatchWorkItem {
                    if process.isRunning { process.terminate() }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)

                // stderr letto a parte, altrimenti un processo loquace si blocca sul pipe pieno.
                var errorText = ""
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async {
                    let data = errors.fileHandleForReading.readDataToEndOfFile()
                    errorText = String(data: data, encoding: .utf8) ?? ""
                    group.leave()
                }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                group.wait()
                let timedOut = !watchdog.isCancelled && process.terminationReason == .uncaughtSignal
                watchdog.cancel()

                if timedOut {
                    continuation.resume(throwing: ClaudeError.timeout)
                    return
                }
                if !errorText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Log.info("claude stderr: \(errorText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))")
                }
                guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    let raw = String(data: data, encoding: .utf8) ?? ""
                    continuation.resume(throwing: ClaudeError.failed(raw.isEmpty ? "nessuna risposta (uscita \(process.terminationStatus))" : String(raw.prefix(300))))
                    return
                }
                let text = object["result"] as? String ?? ""
                if object["is_error"] as? Bool == true || process.terminationStatus != 0 {
                    continuation.resume(throwing: ClaudeError.failed(text.isEmpty ? "uscita \(process.terminationStatus)" : String(text.prefix(300))))
                    return
                }
                continuation.resume(returning: text)
            }
        }
    }
}

/// Una conversazione che resta aperta per tutta la chiamata: `claude -p` in modalità
/// stream-json, un messaggio per evento, un turno alla volta.
///
/// Claude Code chiude il turno (`result`) qualche secondo dopo che il testo della
/// risposta è completo: chi ha fretta passa `early` a `send` e riceve il testo appena
/// arriva; il turno successivo parte comunque solo dopo `result`.
final class ClaudeSession {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let errors = Pipe()
    private let queue = DispatchQueue(label: "it.callcopilot.claude")
    private var buffer = Data()
    private var pending: CheckedContinuation<String, Error>?
    private var timeoutItem: DispatchWorkItem?
    /// Risposte di turni già scaduti, da ignorare quando arrivano.
    private var staleResults = 0
    /// Chi vuole la risposta appena il testo è completo: restituisce vero se gli basta.
    private var early: ((String) -> Bool)?
    private var earlyDelivered = false
    private var turnText = ""
    private let turnTimeout: TimeInterval
    private(set) var sessionId: String?
    private(set) var lastTurnSeconds: Double = 0

    var isRunning: Bool { process.isRunning }

    /// `lean`: solo il modello e il prompt. Niente strumenti, server MCP, comandi,
    /// impostazioni o hook dell'utente: meno testo a ogni richiesta, e niente che possa
    /// allungare un turno.
    init(systemPrompt: String, model: String, turnTimeout: TimeInterval = Config.claudeTurnTimeoutSeconds, lean: Bool = false) throws {
        guard let binary = ClaudeCodeLocator.find() else { throw ClaudeError.notInstalled }
        self.turnTimeout = turnTimeout
        process.executableURL = URL(fileURLWithPath: binary)
        var arguments = [
            "-p",
            "--model", model,
            "--input-format", "stream-json",
            "--output-format", "stream-json",
            "--verbose",
            "--system-prompt", systemPrompt,
        ]
        if lean {
            arguments += [
                "--tools", "",
                "--strict-mcp-config",
                "--disable-slash-commands",
                "--setting-sources", "",
                "--no-session-persistence",
            ]
        }
        process.arguments = arguments
        process.environment = ClaudeCodeLocator.environment()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self, !data.isEmpty else { return }
            self.queue.async { self.consume(data) }
        }
        errors.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
            Log.info("claude stderr: \(text.prefix(500))")
        }
        process.terminationHandler = { [weak self] finished in
            self?.queue.async { self?.handleTermination(finished.terminationStatus) }
        }
        try process.run()
        Log.info("Sessione Claude Code (\(model)\(lean ? ", leggera" : "")) avviata")
    }

    /// Un turno: manda il messaggio e aspetta la chiusura del turno. Con `early`, il
    /// testo della risposta viene consegnato anche prima, appena è completo.
    func send(_ text: String, early: ((String) -> Bool)? = nil) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.pending == nil else {
                    continuation.resume(throwing: ClaudeError.busy)
                    return
                }
                guard self.process.isRunning else {
                    continuation.resume(throwing: ClaudeError.failed("processo chiuso"))
                    return
                }
                let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": text]]
                guard var data = try? JSONSerialization.data(withJSONObject: message) else {
                    continuation.resume(throwing: ClaudeError.failed("messaggio non serializzabile"))
                    return
                }
                data.append(0x0A)
                self.pending = continuation
                self.early = early
                self.earlyDelivered = false
                self.turnText = ""
                self.input.fileHandleForWriting.write(data)
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.pending != nil else { return }
                    self.staleResults += 1
                    self.fail(.timeout)
                }
                self.timeoutItem = item
                self.queue.asyncAfter(deadline: .now() + self.turnTimeout, execute: item)
            }
        }
    }

    func close() {
        queue.async {
            self.fail(.failed("sessione chiusa"))
            try? self.input.fileHandleForWriting.close()
            if self.process.isRunning { self.process.terminate() }
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = Data(buffer[buffer.startIndex..<newline])
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line: line)
        }
    }

    private func handle(line: Data) {
        guard !line.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let type = object["type"] as? String else { return }
        if let id = object["session_id"] as? String { sessionId = id }
        if type == "assistant" {
            handleAssistant(object)
            return
        }
        guard type == "result" else { return }
        if staleResults > 0 {
            staleResults -= 1
            Log.info("claude: risposta in ritardo ignorata")
            return
        }
        timeoutItem?.cancel()
        if let milliseconds = object["duration_ms"] as? Double { lastTurnSeconds = milliseconds / 1000 }
        let text = object["result"] as? String ?? ""
        let continuation = pending
        pending = nil
        if object["is_error"] as? Bool == true {
            continuation?.resume(throwing: ClaudeError.failed(String(text.prefix(300))))
        } else {
            continuation?.resume(returning: text)
        }
    }

    /// Il testo della risposta, prima che il turno si chiuda. Non per i turni scaduti.
    private func handleAssistant(_ object: [String: Any]) {
        guard staleResults == 0, pending != nil, !earlyDelivered, let early,
              let message = object["message"] as? [String: Any],
              let content = message["content"] as? [[String: Any]] else { return }
        for block in content where block["type"] as? String == "text" {
            turnText += block["text"] as? String ?? ""
        }
        if !turnText.isEmpty, early(turnText) {
            earlyDelivered = true
        }
    }

    private func fail(_ error: ClaudeError) {
        timeoutItem?.cancel()
        let continuation = pending
        pending = nil
        continuation?.resume(throwing: error)
    }

    private func handleTermination(_ status: Int32) {
        Log.info("Sessione Claude Code terminata (\(status))")
        fail(.failed("processo terminato (\(status))"))
    }
}
