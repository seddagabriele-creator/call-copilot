import Foundation

/// Una chiamata in ascolto: permessi, due flussi (io / l'altro), trascrizione su file.
final class ListeningSession {
    enum State {
        case idle
        case starting
        case listening
        case failed(String)
    }

    var onPartial: ((Speaker, String) -> Void)?
    var onStateChange: ((State) -> Void)?

    private(set) var state: State = .idle {
        didSet { onStateChange?(state) }
    }

    var isRunning: Bool {
        if case .listening = state { return true }
        return false
    }

    private var pipelines: [StreamPipeline] = []
    private var store: TranscriptStore?

    func start() {
        switch state {
        case .starting, .listening: return
        case .idle, .failed: break
        }
        state = .starting
        Task { await self.startAsync() }
    }

    func stop() {
        stopPipelines()
        store = nil
        if case .idle = state { return }
        state = .idle
        Log.info("Ascolto fermato")
    }

    private func startAsync() async {
        do {
            try await Permissions.request()
            let store = try TranscriptStore()
            let me = try StreamPipeline(speaker: .me, source: MicCapture())
            let them = try StreamPipeline(speaker: .them, source: SystemAudioCapture())
            for pipeline in [me, them] {
                pipeline.onPartial = { [weak self] speaker, text in
                    self?.onPartial?(speaker, text)
                }
                pipeline.onUtterance = { [weak self] utterance in
                    store.append(utterance)
                    self?.onPartial?(utterance.speaker, utterance.text)
                }
            }
            try await me.start()
            try await them.start()
            self.store = store
            pipelines = [me, them]
            state = .listening
            Log.info("In ascolto. Trascrizione: \(store.fileURL.path)")
        } catch {
            stopPipelines()
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Log.error("Avvio fallito: \(message)")
            state = .failed(message)
        }
    }

    private func stopPipelines() {
        pipelines.forEach { $0.stop() }
        pipelines = []
    }
}
