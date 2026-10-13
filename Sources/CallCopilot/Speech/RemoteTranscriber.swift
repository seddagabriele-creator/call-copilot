import AVFoundation
import Speech

/// Un `Transcriber` che gira in un processo separato (l'eseguibile dell'app con
/// `--recognizer`), perché macOS concede un solo riconoscimento locale alla volta per
/// processo. Stessa interfaccia del Transcriber locale; l'audio viaggia su stdin come
/// Float32 mono, i risultati tornano da stdout come righe JSON.
final class RemoteTranscriber: SpeechTranscribing {
    var onUpdate: ((_ text: String, _ isFinal: Bool) -> Void)?
    var onConfidence: ((Double) -> Void)?
    var onFailure: ((String) -> Void)?

    private let queue: DispatchQueue
    private let languageName: String
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var pending = Data()
    private var sentFormat = false
    private var converter: AVAudioConverter?
    private var monoFormat: AVAudioFormat?
    private var requestStart = Date()
    private var stopped = false

    var secondsSinceRequestStart: TimeInterval { Date().timeIntervalSince(requestStart) }

    init(locale: Locale, languageName: String, queue: DispatchQueue) throws {
        self.queue = queue
        self.languageName = languageName
        // Le stesse verifiche del Transcriber locale, per fallire subito e con lo stesso messaggio.
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw CopilotError.localeUnavailable(language: languageName)
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw CopilotError.onDeviceUnavailable(language: languageName)
        }
        guard let executable = Bundle.main.executableURL else {
            throw CopilotError.localeUnavailable(language: languageName)
        }
        process.executableURL = executable
        process.arguments = ["--recognizer", locale.identifier, languageName]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.standardError
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self, !data.isEmpty else { return }
            self.queue.async { self.receive(data) }
        }
        process.terminationHandler = { [weak self] process in
            guard let self else { return }
            self.queue.async {
                guard !self.stopped else { return }
                self.onFailure?("riconoscitore separato terminato (codice \(process.terminationStatus))")
            }
        }
        try process.run()
        Log.info("Riconoscitore \(languageName) avviato in un processo separato (pid \(process.processIdentifier))")
    }

    deinit {
        output.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
    }

    func start() {
        requestStart = Date()
        send(.start)
    }

    func stop() {
        stopped = true
        send(.stop)
        output.fileHandleForReading.readabilityHandler = nil
        try? input.fileHandleForWriting.close()
    }

    func restart() {
        requestStart = Date()
        send(.restart)
    }

    func ensureRequest() {
        requestStart = Date()
        send(.ensure)
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let mono = asMonoFloat(buffer), let channel = mono.floatChannelData?[0] else { return }
        let count = Int(mono.frameLength)
        guard count > 0 else { return }
        if !sentFormat {
            sentFormat = true
            var rate = mono.format.sampleRate
            send(.format, payload: Data(bytes: &rate, count: MemoryLayout<Float64>.size))
        }
        send(.audio, payload: Data(bytes: channel, count: count * MemoryLayout<Float>.size))
    }

    /// L'helper vuole Float32 mono: il microfono lo è già, l'audio di sistema di solito anche.
    private func asMonoFloat(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let format = buffer.format
        if format.commonFormat == .pcmFormatFloat32, format.channelCount == 1, !format.isInterleaved {
            return buffer
        }
        if monoFormat == nil || converter == nil {
            guard let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: format.sampleRate, channels: 1, interleaved: false),
                  let converter = AVAudioConverter(from: format, to: mono) else { return nil }
            monoFormat = mono
            self.converter = converter
        }
        guard let monoFormat, let converter,
              let out = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: buffer.frameLength) else { return nil }
        do {
            try converter.convert(to: out, from: buffer)
        } catch {
            return nil
        }
        return out
    }

    private func send(_ type: HelperFrameType, payload: Data = Data()) {
        guard process.isRunning || type == .stop else { return }
        try? input.fileHandleForWriting.write(contentsOf: HelperFrame.encode(type, payload: payload))
    }

    private func receive(_ data: Data) {
        pending.append(data)
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending.subdata(in: pending.startIndex..<newline)
            pending.removeSubrange(pending.startIndex...newline)
            handle(line: line)
        }
    }

    private func handle(line: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let event = object["event"] as? String else { return }
        switch event {
        case "update":
            onUpdate?(object["text"] as? String ?? "", object["final"] as? Bool ?? false)
        case "confidence":
            if let value = object["value"] as? Double { onConfidence?(value) }
        case "failure", "error":
            onFailure?(object["message"] as? String ?? "errore sconosciuto nel riconoscitore separato")
        case "ready":
            Log.info("Riconoscitore \(languageName) separato pronto")
        default:
            break
        }
    }
}
