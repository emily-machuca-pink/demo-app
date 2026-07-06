//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// A collection of errors related to audio device operations.
///
/// `AudioDeviceError` represents the failures that can occur while
/// configuring or capturing from the device microphone.
enum AudioDeviceError: LocalizedError {
    /// The audio engine could not be started.
    ///
    /// Typical causes:
    /// - The audio session could not be activated
    /// - The input node has no available hardware route
    case cannotStartEngine

    /// The input node reported an invalid capture format (0 Hz or 0 channels).
    ///
    /// Typical causes:
    /// - The audio session is not active or has no input route
    /// - Voice processing was enabled under an unsupported session category
    /// - Running on the Simulator without a configured input device
    case invalidInputFormat

    /// The app is not authorized to use the microphone.
    ///
    /// Meaning:
    /// - Authorization status is `.denied` or `.restricted`
    case notAuthorized

    // MARK: - Computed Properties

    var errorDescription: String? {
        switch self {
        case .cannotStartEngine:
            "The audio engine could not be started."

        case .invalidInputFormat:
            "The microphone reported an invalid audio format."

        case .notAuthorized:
            "This app doesn't have permission to use the microphone."
        }
    }
}
