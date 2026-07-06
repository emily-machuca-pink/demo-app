//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation

/// Groups audio buffers into speech chunks using energy-based voice-activity detection.
///
/// Buffers are accumulated once speech is detected. A chunk is flushed when the
/// speaker pauses long enough (`silenceThreshold`) or when the chunk reaches its
/// maximum duration (`maxChunkDuration`). Chunks shorter than
/// `minimumSpeechDuration` are discarded as noise.
final class VADBufferManager {
    // MARK: - Private Properties

    private let configuration: SpeechProcessorConfiguration
    private let energyDetector = AudioEnergyDetector()
    private let format: AVAudioFormat

    private var hasDetectedSpeech = false
    private var pendingBuffers: [AVAudioPCMBuffer] = []
    private var pendingDuration: TimeInterval = 0
    private var speechDuration: TimeInterval = 0
    private var trailingSilenceDuration: TimeInterval = 0

    // MARK: - Initializer

    /// Creates a new VAD buffer manager.
    ///
    /// - Parameters:
    ///   - format: The audio format of the incoming buffers.
    ///   - configuration: The thresholds that drive chunking decisions.
    init(format: AVAudioFormat, configuration: SpeechProcessorConfiguration) {
        self.configuration = configuration
        self.format = format
    }

    // MARK: - Instance methods

    /// Appends a buffer and returns a completed chunk when one is available.
    ///
    /// - Parameter buffer: The next captured audio buffer.
    /// - Returns: The buffers of a completed speech chunk, or an empty array
    ///            if no chunk is ready yet.
    func append(_ buffer: AVAudioPCMBuffer) -> [AVAudioPCMBuffer] {
        guard buffer.frameLength > 0 else { return [] }

        let bufferDuration = TimeInterval(buffer.frameLength) / format.sampleRate
        let rms = energyDetector.rmsEnergy(for: buffer)
        let isSpeech = rms >= configuration.rmsThreshold

        if isSpeech {
            hasDetectedSpeech = true
            speechDuration += bufferDuration
            trailingSilenceDuration = 0
        } else if hasDetectedSpeech {
            trailingSilenceDuration += bufferDuration
        }

        if hasDetectedSpeech {
            pendingBuffers.append(buffer)
            pendingDuration += bufferDuration
        }

        guard hasDetectedSpeech else { return [] }

        let silenceCompletedSentence =
            trailingSilenceDuration >= configuration.silenceThreshold &&
            speechDuration >= configuration.minimumSpeechDuration

        let chunkReachedMaximumDuration =
            pendingDuration >= configuration.maxChunkDuration &&
            speechDuration >= configuration.minimumSpeechDuration

        if silenceCompletedSentence || chunkReachedMaximumDuration {
            return flush()
        }

        return []
    }

    /// Flushes the pending chunk, returning its buffers when it contains
    /// enough detected speech; otherwise returns an empty array.
    ///
    /// - Returns: The pending buffers, or an empty array when the chunk is discarded.
    func flush() -> [AVAudioPCMBuffer] {
        defer { reset() }

        guard hasDetectedSpeech,
              speechDuration >= configuration.minimumSpeechDuration
        else { return [] }

        return pendingBuffers
    }

    // MARK: - Private methods

    private func reset() {
        pendingBuffers.removeAll(keepingCapacity: true)
        pendingDuration = 0
        speechDuration = 0
        trailingSilenceDuration = 0
        hasDetectedSpeech = false
    }
}
