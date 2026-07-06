//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import Foundation

/// A collection of errors related to reading audio from a media file.
enum MediaFileAudioSourceError: LocalizedError {
    /// The asset reader could not be configured or failed while reading.
    case cannotReadAudio

    /// The file contains no audio track.
    case noAudioTrack

    // MARK: - Computed Properties

    var errorDescription: String? {
        switch self {
        case .cannotReadAudio:
            "The audio track could not be read."

        case .noAudioTrack:
            "The file contains no audio track."
        }
    }
}

/// An audio buffer source that reads the audio track of a media file.
///
/// `MediaFileAudioSource` decodes the audio track of a video or audio file
/// with `AVAssetReader` and forwards PCM buffers to the registered
/// `AudioOutputProcessor` instances, faster than real time. When the file
/// ends, the processors are finalized so their pipelines can flush — for
/// speech, this delivers the final transcription results.
///
/// Reading a file requires no microphone permission and does not touch the
/// shared audio session.
final class MediaFileAudioSource {
    // MARK: - Private Properties

    private var processors: [ObjectIdentifier: any AudioOutputProcessor] = [:]
    private let queue = DispatchQueue(label: "com.pinktech.demo.file.audio.queue")
    private var readingTask: Task<Void, Never>?

    // MARK: - Properties

    /// The current lifecycle state of the source.
    ///
    /// Starts as `.initialized` and transitions through `running`, `finished`,
    /// or `failed` according to the component's workflow. See `RecordingState`
    /// for the allowed transitions enforced by the state machine.
    private(set) var state = RecordingState.initialized

    /// The URL of the media file whose audio track is read.
    let url: URL

    // MARK: - Initializer

    /// Creates a new media file audio source.
    ///
    /// Marked `nonisolated` so the source can be created from any context;
    /// it only assigns stored properties.
    ///
    /// - Parameter url: The URL of the video or audio file to read.
    nonisolated init(url: URL) {
        self.url = url
    }

    // MARK: - Private methods

    private func finishProcessors() {
        queue.async {
            self.processors.values.forEach { $0.finishProcessing() }
        }
    }

    private func forward(_ buffer: AVAudioPCMBuffer) {
        queue.async {
            guard self.state == .running else { return }

            let configuration = AudioDeviceConfiguration()
            self.processors.values.forEach { $0.process(buffer, with: configuration) }
        }
    }

    private func readAudioTrack() async {
        do {
            let asset = AVURLAsset(url: url)

            guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
                throw MediaFileAudioSourceError.noAudioTrack
            }

            let reader = try AVAssetReader(asset: asset)

            let outputSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsNonInterleaved: false
            ]

            let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)

            guard reader.canAdd(output) else {
                throw MediaFileAudioSourceError.cannotReadAudio
            }

            reader.add(output)

            guard reader.startReading() else {
                throw MediaFileAudioSourceError.cannotReadAudio
            }

            while state == .running, !Task.isCancelled {
                guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
                guard let pcmBuffer = sampleBuffer.makePCMBuffer() else { continue }

                forward(pcmBuffer)
            }

            reader.cancelReading()
        } catch {
            print("MediaFileAudioSource: reading error:", error)
        }

        finishProcessors()

        if state.canTransition(to: .finished) {
            state = .finished
        }
    }
}

extension MediaFileAudioSource: AudioBufferSource {
    // MARK: - AudioBufferSource

    /// Registers a processor to receive the file's audio buffers.
    func add(_ processor: any AudioOutputProcessor) {
        queue.async {
            self.processors[ObjectIdentifier(processor)] = processor
        }
    }

    /// Files are read directly; the shared audio session is not used.
    func configureAudioSessionIfNeeded() throws {}

    /// Stops reading the file and finalizes the registered processors.
    func endAudioCapture() {
        readingTask?.cancel()
        readingTask = nil

        if state.canTransition(to: .finished) {
            state = .finished
        }

        finishProcessors()
    }

    /// Unregisters a previously added processor.
    func remove(_ processor: any AudioOutputProcessor) {
        queue.async {
            self.processors.removeValue(forKey: ObjectIdentifier(processor))
        }
    }

    /// Reading a local file requires no microphone permission.
    func requestAudioAccess() async -> Bool {
        true
    }

    /// Starts decoding the file's audio track and forwarding its buffers.
    func startAudioCapture() throws {
        guard state.canTransition(to: .running) else { return }

        state = .running

        readingTask = Task { [weak self] in
            await self?.readAudioTrack()
        }
    }
}
