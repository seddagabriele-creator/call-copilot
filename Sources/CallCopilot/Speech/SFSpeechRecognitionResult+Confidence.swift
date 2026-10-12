import Speech

extension SFSpeechRecognitionResult {
    /// Confidenza media dei segmenti, pesata sulla durata; nil se il riconoscitore non la fornisce.
    var meanConfidence: Double? {
        let segments = bestTranscription.segments
        guard !segments.isEmpty else { return nil }
        let totalDuration = segments.reduce(0.0) { $0 + $1.duration }
        let value: Double
        if totalDuration > 0 {
            value = segments.reduce(0.0) { $0 + Double($1.confidence) * $1.duration } / totalDuration
        } else {
            value = segments.reduce(0.0) { $0 + Double($1.confidence) } / Double(segments.count)
        }
        return value > 0 ? value : nil
    }
}
