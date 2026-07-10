//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// A collection of errors related to the speech processing pipeline.
///
/// `SpeechProcessorError` represents the failures that can occur while
/// creating or running the on-device transcription pipeline.
enum SpeechProcessorError: LocalizedError {
    /// No audio format compatible with the transcriber was found.
    ///
    /// Typical causes:
    /// - The requested locale's speech assets are unavailable
    /// - The analyzer modules could not agree on a common format
    case audioFormatUnavailable

    /// An `AVAudioConverter` could not be created between the microphone
    /// format and the analyzer's expected format.
    case converterUnavailable
    
    case unsupportedRecognizer

    /// The app is not authorized to use speech recognition.
    ///
    /// Meaning:
    /// - Authorization status is `.denied` or `.restricted`
    case notAuthorized

    // MARK: - Computed Properties

    var errorDescription: String? {
        switch self {
        case .audioFormatUnavailable:
            "No compatible audio format was found for transcription."

        case .converterUnavailable:
            "The audio converter could not be created."
            
        case .unsupportedRecognizer:
            "Unsupported Recognizer"

        case .notAuthorized:
            "This app doesn't have permission to use speech recognition."
        }
    }
}
