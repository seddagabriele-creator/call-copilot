import Foundation

/// Prompt e template: nel bundle dell'app (li copia scripts/bundle.sh), oppure
/// nella cartella del progetto quando si esegue dal sorgente.
enum Resources {
    static func prompt(_ name: String) -> String? {
        read("prompts/\(name).md")
    }

    static func briefTemplate(_ kind: String) -> String? {
        read("briefs/\(kind).md") ?? read("docs/briefs/\(kind).md")
    }

    private static func read(_ relativePath: String) -> String? {
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent(relativePath))
        }
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(relativePath))
        for url in candidates {
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                return text
            }
        }
        return nil
    }
}
