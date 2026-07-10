import Foundation

struct SpeechTranscriptResult: Sendable {

    let text: String

    let isFinal: Bool

    let alternatives: [String]

}
