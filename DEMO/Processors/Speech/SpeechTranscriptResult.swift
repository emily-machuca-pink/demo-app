import Foundation

struct SpeechTranscriptResult: Sendable {

    /// The complete transcript recognized so far.
    ///
    /// Processors should normalize their engine-specific results so consumers
    /// can assign this value directly instead of appending segments.
    let text: String

    let isFinal: Bool

    let alternatives: [String]

    let segments: [SpeechTranscriptSegment]
}
