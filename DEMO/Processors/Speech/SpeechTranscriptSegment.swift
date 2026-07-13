
//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// A time-aligned span of text within a `SpeechTranscriptResult`.
///
/// Both supported engines (`SFSpeechRecognizer` and `SpeechAnalyzer`/`SpeechTranscriber`)
/// can report a breakdown of the transcript into smaller spans with a start
/// time and a duration. `SpeechTranscriptSegment` normalizes both into a
/// single, engine-independent shape so that features built on top of it
/// (word highlighting during playback, closed captions/SRT generation,
/// scrubbing to a spoken phrase, checklist matching against a time window,
/// etc.) never need to know which engine produced the transcript.
///
/// Granularity note: `SFSpeechRecognizer` segments are typically per-word,
/// while `SpeechAnalyzer` runs can be per-word or per-token depending on
/// locale and punctuation. Consumers that need a specific granularity
/// (e.g. "words only") should treat `text` as opaque and split further if
/// needed, rather than assuming one word per segment.
struct SpeechTranscriptSegment: Sendable, Equatable {

    /// The recognized text covered by this segment.
    let text: String

    /// The position of this segment within the audio, in seconds.
    let timeRange: SpeechTimeRange

    /// The engine's confidence in this segment, from `0` to `1`.
    ///
    /// `nil` when the engine did not report a confidence value for this
    /// segment (for example, `SFSpeechRecognizer` only reports meaningful
    /// confidence on final results). Consumers should treat a missing
    /// confidence as "unknown", not as zero.
    let confidence: Double?
}

/// A simple, `Codable`-friendly time range expressed in seconds.
///
/// Deliberately not `CMTimeRange` or any framework-specific type: keeping
/// this a plain value type is what lets both processors and any consumer
/// (including subtitle export or JSON serialization for other tools) share
/// it without importing `CoreMedia` or `Speech`.
struct SpeechTimeRange: Sendable, Equatable {

    /// The start of the segment, in seconds from the beginning of the session.
    let start: TimeInterval

    /// The duration of the segment, in seconds.
    let duration: TimeInterval

    /// The end of the segment, in seconds from the beginning of the session.
    var end: TimeInterval { start + duration }
}
