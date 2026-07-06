//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// A collection of errors related to video device operations.
///
/// `VideoDeviceError` represents the failures that can occur while configuring
/// the capture session, capturing photos, or recording videos.
enum VideoDeviceError: LocalizedError {
    /// The capture input could not be added to the session.
    ///
    /// Typical causes:
    /// - The session preset/active format is incompatible with the input
    /// - `canAddInput(_:)` returned `false` (e.g., too many inputs)
    /// - Camera permission not granted
    case cannotAddInput

    /// The capture output could not be added to the session.
    ///
    /// Typical causes:
    /// - `canAddOutput(_:)` returned `false` for the current preset/format
    /// - Conflicting outputs or unsupported configuration
    case cannotAddOutput

    /// No matching video capture device was found.
    ///
    /// Typical causes:
    /// - No available camera (hardware or permission constraints)
    /// - Device temporarily unavailable or in use by another session
    case captureDeviceNotFound

    /// The capture session hasn't been configured yet.
    ///
    /// This error is used when the device cannot be used because
    /// `configure()` hasn't completed successfully.
    case needsConfiguration

    /// The app is not authorized to use the camera.
    ///
    /// Meaning:
    /// - Authorization status is `.denied` or `.restricted`
    case notAuthorized

    /// A video recording is already in progress.
    case recordingAlreadyInProgress

    /// No video recording is currently in progress.
    case recordingNotInProgress

    // MARK: - Computed Properties

    var errorDescription: String? {
        switch self {
        case .cannotAddInput:
            "The camera input could not be added."

        case .cannotAddOutput:
            "The camera output could not be added."

        case .captureDeviceNotFound:
            "No camera is available on this device."

        case .needsConfiguration:
            "The capture session is not configured."

        case .notAuthorized:
            "This app doesn't have permission to use the camera."

        case .recordingAlreadyInProgress:
            "A recording is already in progress."

        case .recordingNotInProgress:
            "No recording is currently in progress."
        }
    }
}
