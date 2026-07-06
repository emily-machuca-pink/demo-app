//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import Foundation

/// A configurable set of microphone capture parameters for the audio pipeline.
///
/// Centralizes choices that affect how the shared `AVAudioSession` is configured
/// and how microphone audio is captured (tap buffer size, preferred sample rate)
/// before buffers are forwarded to the registered audio output processors.
///
/// Declared `nonisolated` because it is plain data used by the capture layer,
/// which runs on its own queues rather than on the main actor.
nonisolated struct AudioDeviceConfiguration {
    // MARK: - Static Properties

    /// Default preferred hardware sample rate (48 kHz).
    static let preferredSampleRateDefault: Double = 48_000

    /// Default number of frames delivered per tap callback.
    static let tapBufferSizeDefault: AVAudioFrameCount = 2048

    // MARK: - Properties

    /// The audio session category applied while capturing.
    ///
    /// `.record` (default) is appropriate for standalone speech capture. Use
    /// `.playAndRecord` when sharing the microphone with other capture pipelines.
    var category: AVAudioSession.Category = .record

    /// Whether the shared audio session is deactivated when capture ends.
    ///
    /// Set to `false` when another component (such as an `AVCaptureSession`)
    /// still needs the audio session after this device stops capturing.
    var deactivatesSessionOnEnd = true

    /// Whether Apple's voice processing is enabled on the engine's input node.
    ///
    /// When `true`, the input node applies system echo cancellation and noise
    /// suppression, so captured buffers contain mostly voice. Requires the
    /// `.playAndRecord` category — the device ignores this flag under other
    /// categories, where enabling voice processing would corrupt the input
    /// format. Defaults to `false`.
    var isVoiceProcessingEnabled = false

    /// The audio session mode applied while capturing.
    ///
    /// `.measurement` (default) minimizes system-supplied signal processing,
    /// which is preferable for speech analysis pipelines.
    var mode: AVAudioSession.Mode = .measurement

    /// The audio session category options applied while capturing.
    var options: AVAudioSession.CategoryOptions = []

    /// Preferred hardware sample rate in hertz.
    ///
    /// The system treats this value as a hint and may select a different rate
    /// depending on the current route and hardware capabilities.
    var preferredSampleRate = preferredSampleRateDefault

    /// The number of frames delivered on each microphone tap callback.
    ///
    /// Smaller values reduce latency at the cost of more frequent callbacks.
    var tapBufferSize = tapBufferSizeDefault
}
