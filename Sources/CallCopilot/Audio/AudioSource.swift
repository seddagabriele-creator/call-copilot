import AVFoundation

/// Una sorgente di audio PCM. I buffer arrivano su una coda interna della sorgente.
protocol AudioSource: AnyObject {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)? { get set }
    /// La sorgente è ripartita da sola (dispositivo cambiato, flusso interrotto): c'è
    /// stato un buco e il formato può essere diverso.
    var onRestart: (() -> Void)? { get set }
    func start() async throws
    func stop()
}
