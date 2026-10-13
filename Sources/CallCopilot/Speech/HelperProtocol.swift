import Foundation

/// Protocollo tra l'app e il riconoscitore in processo separato (vedi RecognizerHelper).
/// App → helper (stdin): frame binari [tipo: 1 byte][lunghezza: UInt32 little endian][dati].
/// Helper → app (stdout): una riga JSON per evento, es. {"event":"update","text":"…","final":false}.
enum HelperFrameType: UInt8 {
    /// Dati: frequenza di campionamento (Float64). L'audio è sempre mono Float32.
    case format = 0
    /// Dati: campioni Float32.
    case audio = 1
    case start = 2
    case restart = 3
    case ensure = 4
    case stop = 5
}

struct HelperFrame {
    let type: HelperFrameType
    let payload: Data

    static func encode(_ type: HelperFrameType, payload: Data = Data()) -> Data {
        var data = Data(capacity: 5 + payload.count)
        data.append(type.rawValue)
        var length = UInt32(payload.count).littleEndian
        withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
        data.append(payload)
        return data
    }
}

/// Legge i frame da un FileHandle, bloccando finché non ne arriva uno intero.
final class HelperFrameReader {
    private let handle: FileHandle
    private var buffer = Data()

    init(handle: FileHandle) {
        self.handle = handle
    }

    /// nil a fine flusso o su un frame malformato.
    func next() -> HelperFrame? {
        while true {
            if let frame = take() { return frame }
            let chunk = handle.availableData
            if chunk.isEmpty { return nil }
            buffer.append(chunk)
        }
    }

    private func take() -> HelperFrame? {
        let header = 5
        guard buffer.count >= header else { return nil }
        let start = buffer.startIndex
        let rawType = buffer[start]
        let length = Int(buffer.subdata(in: (start + 1)..<(start + header)).withUnsafeBytes {
            UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))
        })
        let total = header + length
        guard buffer.count >= total else { return nil }
        let payload = buffer.subdata(in: (start + header)..<(start + total))
        buffer.removeSubrange(start..<(start + total))
        guard let type = HelperFrameType(rawValue: rawType) else { return nil }
        return HelperFrame(type: type, payload: payload)
    }
}
