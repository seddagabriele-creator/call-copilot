import AVFoundation

/// Una sorgente di audio PCM. I buffer arrivano su una coda interna della sorgente.
protocol AudioSource: AnyObject {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)? { get set }
    func start() async throws
    func stop()
}
