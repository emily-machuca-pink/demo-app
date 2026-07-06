//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// A configurable set of voice-activity detection and chunking parameters
/// for the speech processing pipeline.
///
/// Centralizes the thresholds that decide when captured audio contains speech
/// and when a chunk of speech is considered complete.
///
/// Declared `nonisolated` because it is plain data used by the speech pipeline,
/// which runs off the main actor.
nonisolated struct SpeechProcessorConfiguration {
    // MARK: - Static Properties

    /// Default maximum chunk duration (2 seconds).
    static let maxChunkDurationDefault: TimeInterval = 2.0

    /// Default minimum speech duration (180 milliseconds).
    static let minimumSpeechDurationDefault: TimeInterval = 0.18

    /// Default RMS energy threshold.
    ///
    /// Sized for capture-session audio, whose levels are lower than the audio
    /// engine's measurement mode (voice ≈ 0.02, noise floor ≈ 0.008).
    static let rmsThresholdDefault: Float = 0.01

    /// Default trailing silence threshold (700 milliseconds).
    static let silenceThresholdDefault: TimeInterval = 0.7

    // MARK: - Properties

    /// Whether voice-activity filtering is applied before analysis.
    ///
    /// When `true`, captured audio passes through the VAD chunker and only
    /// segments containing detected speech reach the analyzer — background
    /// noise and silence are discarded. Requires tuning `rmsThreshold` to the
    /// capture source: audio from an `AVCaptureSession` is noticeably quieter
    /// than the audio engine's measurement mode, so an aggressive threshold
    /// can discard actual speech.
    ///
    /// When `false` (default), every captured buffer is forwarded unfiltered
    /// and the transcriber handles noise robustly on its own.
    var isVoiceActivityFilteringEnabled = false

    /// The maximum duration a chunk can accumulate before it is flushed,
    /// even if the speaker hasn't paused.
    var maxChunkDuration = maxChunkDurationDefault

    /// The minimum amount of detected speech required for a chunk to be
    /// forwarded instead of discarded as noise.
    var minimumSpeechDuration = minimumSpeechDurationDefault

    /// The RMS energy level above which a buffer is considered speech.
    var rmsThreshold = rmsThresholdDefault

    /// The amount of trailing silence that completes a sentence/chunk.
    var silenceThreshold = silenceThresholdDefault
}
