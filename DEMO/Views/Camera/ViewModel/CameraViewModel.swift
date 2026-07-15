//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import Combine
import Foundation
import UIKit

final class CameraViewModel: ObservableObject {
    /// Represents the possible states of the camera.
    enum State: Equatable {
        /// Camera initialization failed.
        case failed(String)
        
        /// Initial state of the camera.
        case initial
        
        /// Camera is fully configured and running.
        case initialized
        
        /// Camera permissions are being requested.
        case requestingPermission
        
        /// Camera or microphone permission was denied.
        case permissionDenied
    }

    // MARK: - Internal Properties

    /// The task consuming the speech session's transcript stream, if any.
    var transcriptTask: Task<Void, Never>?

    // MARK: - Properties

    /// The speech session that provides live transcription during recordings.
    ///
    /// This property provides access to the high-level speech facade. The view
    /// model only starts and stops it around the recording lifecycle and consumes
    /// its transcript stream; the capture pipeline is owned by the session.
    let speechSession: SpeechSession

    /// The video capture device that manages camera operations and lifecycle.
    ///
    /// This property provides access to the video capture device responsible for
    /// camera operations including video recording, photo capture, and camera
    /// switching. The device encapsulates all camera-related functionality and
    /// provides a high-level interface for camera operations.
    let videoDevice: VideoDevice
    
    private(set) var speechServices: SpeechServices

    // MARK: - Published Properties

    /// Indicates whether a photo capture operation is currently in progress.
    ///
    /// This flag prevents multiple simultaneous photo captures. It's set to `true`
    /// when capture starts and reset to `false` when the capture completes or fails.
    @Published var isCapturingPhoto = false

    /// Indicates whether a video recording is currently in progress.
    ///
    /// This flag drives the recording UI (indicator and record button) and
    /// prevents conflicting operations while the movie output is active.
    @Published var isRecordingVideo = false

    /// The current user-facing state of the camera screen.
    @Published private(set) var state = State.initial
    
    /// The most recently captured media, if any.
    ///
    /// Setting this value drives the presentation of the gallery.
    /// It is cleared through `clearCapturedMedia()`.
    @Published var capturedMedia: Media?

    /// The live transcription text accumulated during the current recording.
    ///
    /// Reset when a new recording starts. Empty while no speech has been
    /// transcribed or when transcription is unavailable.
    @Published var transcript = ""
    
    @Published var segments: [SpeechTranscriptSegment] = []

    // MARK: - Computed Properties

    /// The capture session backing the camera preview layer.
    var session: AVCaptureSession {
        videoDevice.session
    }

    // MARK: - Initializer

    /// Creates a new camera view model.
    ///
    /// - Parameters:
    ///   - videoDevice: The video capture device. Defaults to a new `VideoDevice`.
    ///   - speechSession: The speech session used for live transcription. When
    ///     `nil` (default), a session is created using the video device as its
    ///     audio source, so transcription reads the same microphone samples the
    ///     movie recording uses.
    ///
    /// Marked `nonisolated` so it can be called from nonisolated contexts,
    /// such as a SwiftUI view's initializer; it only assigns stored properties.
    nonisolated init(
        videoDevice: VideoDevice = VideoDevice(),
        speechServices: SpeechServices = SpeechServices(),
        speechSession: SpeechSession? = nil
    ) {
        self.speechSession = speechSession ?? SpeechSession(source: videoDevice, broadcaster: speechServices.broadcaster)
        self.speechServices = speechServices
        self.videoDevice = videoDevice
    }

    // MARK: - Lifecycle
    
    /// Clears the captured media, dismissing the gallery.
    func clearCapturedMedia() {
        capturedMedia = nil
    }

    /// Requests permissions, configures the device, and starts the capture session.
    ///
    /// This function drives the screen through its states: it requests camera
    /// (and microphone) access, configures the capture session once, and starts
    /// it. Failures surface through the `state` property for user feedback.
    func startCamera() async {
        state = .requestingPermission
        
        let cameraAccess = await videoDevice.requestAccess()
        let microphoneAccess = await videoDevice.requestAudioAccess()
        
        guard cameraAccess, microphoneAccess else {
            state = .permissionDenied
            return
        }
        
        Task {
            await speechSession.prepare()
        }
        
        do {
            try await videoDevice.configure()
            videoDevice.startCapturing()
            state = .initialized
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Stops the capture session, any in-flight recording, and the transcription pipeline.
    func stopCamera() {
        endSpeech()

        isRecordingVideo = false
        videoDevice.endCapturing()
    }

    // MARK: - Internal methods

    /// Publishes a user-displayable error through the screen state.
    ///
    /// - Parameter message: The localized message to surface.
    func didReceiveError(_ message: String) {
        state = .failed(message)
    }
}
