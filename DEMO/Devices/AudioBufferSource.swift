//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// Protocol defining the interface for a source of captured audio buffers.
///
/// An `AudioBufferSource` produces microphone PCM buffers and forwards them to
/// registered `AudioOutputProcessor` instances. It abstracts where the audio
/// comes from: a standalone `AVAudioEngine` (`AudioDevice`), the audio output
/// of an `AVCaptureSession` (`VideoDevice`), or a test double. Consumers such
/// as `SpeechSession` remain agnostic of the underlying capture pipeline.
protocol AudioBufferSource: AnyObject {
    /// Registers a processor to receive captured audio buffers.
    ///
    /// - Parameter processor: The processor instance to register.
    func add(_ processor: any AudioOutputProcessor)

    /// Configures the shared audio session if this source owns it.
    ///
    /// Sources that manage their own `AVAudioSession` (such as the standalone
    /// audio device) configure it here; sources whose session is managed by a
    /// capture pipeline implement this as a no-op.
    ///
    /// - Throws: Any error from activating the shared audio session.
    func configureAudioSessionIfNeeded() throws

    /// Stops forwarding audio and finalizes the registered processors.
    func endAudioCapture()

    /// Requests microphone permission from the user.
    ///
    /// - Returns: `true` if access is granted; otherwise, `false`.
    @discardableResult
    func requestAudioAccess() async -> Bool

    /// Unregisters a previously added processor.
    ///
    /// - Parameter processor: The processor instance to remove.
    func remove(_ processor: any AudioOutputProcessor)

    /// Starts capturing and forwarding audio to the registered processors.
    ///
    /// - Throws: An error if the source cannot start capturing.
    func startAudioCapture() throws
}
