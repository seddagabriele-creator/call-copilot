import AVFoundation
import Foundation

/// Modalità "riconoscitore": lo stesso eseguibile dell'app, lanciato con
/// `--recognizer <locale> <nome lingua>`, fa girare un `Transcriber` in un processo a
/// parte. macOS concede un solo riconoscimento locale alla volta per processo: con i
/// due flussi (IO e LORO) nello stesso processo uno dei due moriva subito, sempre con
/// "No speech detected". Audio e comandi arrivano da stdin, i risultati escono su
/// stdout come righe JSON (vedi HelperProtocol).
enum RecognizerHelper {
    private static let output = DispatchQueue(label: "it.callcopilot.helper.output")

    static func run(arguments: [String]) -> Never {
        Log.printsToStdout = false
        Log.tag = "helper"
        guard arguments.count >= 2 else {
            Self.emit(["event": "error", "message": "uso: --recognizer <locale> <nome lingua>"])
            exit(2)
        }
        let locale = Locale(identifier: arguments[0])
        let languageName = arguments[1]
        let queue = DispatchQueue(label: "it.callcopilot.helper")
        let transcriber: Transcriber
        do {
            transcriber = try Transcriber(locale: locale, languageName: languageName, queue: queue)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Self.emit(["event": "error", "message": message])
            exit(2)
        }
        transcriber.onUpdate = { text, isFinal in
            Self.emit(["event": "update", "text": text, "final": isFinal])
        }
        transcriber.onConfidence = { value in
            Self.emit(["event": "confidence", "value": value])
        }
        transcriber.onFailure = { message in
            Self.emit(["event": "failure", "message": message])
        }
        Self.emit(["event": "ready"])

        // I frame si leggono su un thread a parte; il thread principale resta libero per
        // le code di sistema (il framework Speech ne ha bisogno).
        let reader = Thread {
            var format: AVAudioFormat?
            let frames = HelperFrameReader(handle: FileHandle.standardInput)
            while let frame = frames.next() {
                switch frame.type {
                case .format:
                    guard frame.payload.count >= MemoryLayout<Float64>.size else { continue }
                    let rate = frame.payload.withUnsafeBytes { $0.loadUnaligned(as: Float64.self) }
                    format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)
                case .audio:
                    guard let format, let buffer = Self.makeBuffer(frame.payload, format: format) else { continue }
                    queue.async { transcriber.append(buffer) }
                case .start:
                    queue.async { transcriber.start() }
                case .restart:
                    queue.async { transcriber.restart() }
                case .ensure:
                    queue.async { transcriber.ensureRequest() }
                case .stop:
                    queue.sync { transcriber.stop() }
                    exit(0)
                }
            }
            queue.sync { transcriber.stop() }
            exit(0)
        }
        reader.start()
        dispatchMain()
    }

    private static func makeBuffer(_ payload: Data, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let count = payload.count / MemoryLayout<Float>.size
        guard count > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            memcpy(channel, base, count * MemoryLayout<Float>.size)
        }
        return buffer
    }

    private static func emit(_ event: [String: Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject: event) else { return }
        data.append(0x0A)
        output.sync {
            try? FileHandle.standardOutput.write(contentsOf: data)
        }
    }
}
