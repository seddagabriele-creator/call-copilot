import AVFoundation

/// Un riconoscitore vocale su un flusso di buffer: quello locale (`Transcriber`) o lo
/// stesso fatto girare in un processo separato (`RemoteTranscriber`).
/// Tutti i metodi vanno chiamati sulla coda del flusso; anche i callback arrivano lì.
protocol SpeechTranscribing: AnyObject {
    var onUpdate: ((_ text: String, _ isFinal: Bool) -> Void)? { get set }
    var onConfidence: ((Double) -> Void)? { get set }
    var onFailure: ((String) -> Void)? { get set }
    var secondsSinceRequestStart: TimeInterval { get }
    func start()
    func stop()
    func restart()
    func ensureRequest()
    func append(_ buffer: AVAudioPCMBuffer)
}
