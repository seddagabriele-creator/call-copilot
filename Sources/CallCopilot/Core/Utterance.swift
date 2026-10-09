import Foundation

/// Un turno di parola chiuso.
struct Utterance {
    let speaker: Speaker
    let text: String
    let start: Date
    let end: Date
    let wordCount: Int
}
