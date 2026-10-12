import Foundation

/// Dal racconto dell'utente (più allegati) al brief, con Opus e prompts/brief.md.
enum BriefBuilder {
    static let maxAttachmentCharacters = 60_000

    static func build(kind: BriefKind, languageCode: String, story: String, attachments: [URL]) async throws -> String {
        guard let prompt = Resources.prompt("brief"), let template = Resources.briefTemplate(kind.rawValue) else {
            throw ClaudeError.failed("prompt o template del brief non trovati nell'app")
        }
        let name = Settings.userName
        let system = prompt
            .replacingOccurrences(of: "{{NOME}}", with: name)
            .replacingOccurrences(of: "{{TEMPLATE}}", with: "docs/briefs/\(kind.rawValue).md")

        var input = """
        # Tipo di chiamata
        \(kind.title)

        # Lingua della chiamata
        \(Settings.languageName(for: languageCode))

        # Template da seguire

        \(template)

        # Racconto di \(name)

        \(story)

        """
        for url in attachments {
            let text = AttachmentReader.text(of: url) ?? "(impossibile leggere il file)"
            input += "\n# Allegato: \(url.lastPathComponent)\n\n\(text.prefix(maxAttachmentCharacters))\n"
        }
        return try await ClaudeOneShot.run(
            systemPrompt: system,
            prompt: input,
            model: Config.claudeBriefModel,
            timeout: Config.claudeBriefTimeoutSeconds
        )
    }
}
