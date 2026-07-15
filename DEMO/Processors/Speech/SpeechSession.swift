//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation
import Speech

enum SpeechProcessorFactory {

    static func make(
        engine: SpeechRecognitionEngine,
        locale: Locale,
        configuration: SpeechProcessorConfiguration
    ) async throws -> any SpeechOutputProcessing {

        switch engine {
            
        case .speechAnalyzer:
            
            guard #available(iOS 26, *) else {
                throw SpeechProcessorError.unsupportedRecognizer
            }
            
            return try await SpeechAnalyzerOutputProcessor.create(
                locale: locale,
                configuration: configuration
            )
            
        case .speechRecognizer:
            return try SFSpeechRecognizerOutputProcessor.create(locale: locale)
        }
    }

}
/// A collection of errors related to the speech session lifecycle.
enum SpeechSessionError: LocalizedError {
    /// The session is already capturing and transcribing.
    case alreadyRunning

    // MARK: - Computed Properties

    var errorDescription: String? {
        switch self {
        case .alreadyRunning:
            "The speech session is already running."
        }
    }
}

enum SpeechAuthorization {

    static func requestAccess() async -> Bool {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        return status == .authorized
    }

}

enum SpeechRecognitionEngine: String, CaseIterable, Sendable {
    case speechAnalyzer
    case speechRecognizer
}
/// A high-level facade over the speech transcription pipeline.
///
/// `SpeechSession` owns the full lifecycle so consumers don't need to know
/// about devices, processors, or their start order: it validates microphone
/// and speech-recognition permissions, creates the `SpeechOutputProcessor`
/// (downloading speech assets when needed), registers it with its `AudioDevice`,
/// and starts capturing. Consumers call `start()` to receive the transcript
/// stream and `stop()` to tear everything down.
///
/// The session is context-agnostic: the same API serves live transcription
/// during a video recording, standalone dictation, or any future consumer.
/// The context is expressed only through the configurations provided at creation.
///
/// ```swift
/// let session = SpeechSession(source: videoDevice)
///
/// for await result in try await session.start() {
///     transcript = result.text
/// }
///
/// session.stop()
/// ```
@MainActor
final class SpeechSession {
    // MARK: - Private Properties

    private var isPreparing = false
    private var isStarting = false
    private let locale: Locale
    private var preparedProcessor: (any SpeechOutputProcessing)?
    private var processor: (any SpeechOutputProcessing)?
    private let processorConfiguration: SpeechProcessorConfiguration
    private let source: any AudioBufferSource
    private let engine: SpeechRecognitionEngine
    private let broadcaster: SpeechTranscriptBroadcaster
    private var broadcastTask: Task<Void, Never>?

    // MARK: - Properties

    /// The current lifecycle state of the session.
    ///
    /// Starts as `.initialized` and transitions through `running`, `finished`,
    /// or `failed` according to the component's workflow. See `RecordingState`
    /// for the allowed transitions enforced by the state machine.
    private(set) var state = RecordingState.initialized

    // MARK: - Initializer

    /// Creates a new speech session.
    ///
    /// Marked `nonisolated` so it can be called from nonisolated contexts,
    /// such as a view model's initializer; it only assigns stored properties.
    ///
    /// - Parameters:
    ///   - source: The source of captured audio buffers. Defaults to a standalone
    ///     `AudioDevice`; pass a `VideoDevice` to transcribe the audio of an
    ///     active capture session.
    ///   - locale: The locale used for transcription. Defaults to `es-MX`.
    ///   - processorConfiguration: The voice-activity detection thresholds.
    ///     Defaults to `SpeechProcessorConfiguration()`.
    nonisolated init(
        source: any AudioBufferSource = AudioDevice(),
        locale: Locale = Locale(identifier: "es-MX"),
        engine: SpeechRecognitionEngine = .speechAnalyzer,
        processorConfiguration: SpeechProcessorConfiguration = SpeechProcessorConfiguration(),
        broadcaster: SpeechTranscriptBroadcaster
    ) {
        self.engine = engine
        self.locale = locale
        self.processorConfiguration = processorConfiguration
        self.source = source
        self.broadcaster = broadcaster
    }

    // MARK: - Instance methods

    /// Prepares the speech pipeline ahead of time so `start()` is fast.
    ///
    /// Configures the shared audio session and pre-creates the speech processor,
    /// which downloads the speech assets on first use (potentially slow). Call it
    /// when the consuming screen appears; it is safe to call repeatedly.
    func prepare() async {
        prepareAudioSession()

        guard !isPreparing, preparedProcessor == nil, processor == nil else { return }

        isPreparing = true
        defer { isPreparing = false }

        do {
            preparedProcessor = try await SpeechProcessorFactory.make(
                engine: engine,
                locale: locale,
                configuration: processorConfiguration
            )
        } catch {
            print("SpeechSession: unable to prepare processor:", error)
        }
    }

    /// Configures and activates the shared audio session for capture.
    ///
    /// Call this before starting an `AVCaptureSession` that has
    /// `automaticallyConfiguresApplicationAudioSession` disabled, so the audio
    /// session is configured exactly once and never reconfigured mid-capture.
    func prepareAudioSession() {
        do {
            try source.configureAudioSessionIfNeeded()
        } catch {
            print("SpeechSession: unable to configure audio session:", error)
        }
    }
    
    func transcripts() async -> AsyncStream<SpeechTranscriptResult> {
        await broadcaster.subscribe()
    }

    /// Starts capturing and transcribing.
    ///
    /// Requests microphone and speech-recognition access, builds the
    /// transcription pipeline and starts audio capture.
    ///
    /// Consumers subscribe independently by calling `transcripts()`.
    func start() async throws {
        guard !isStarting, processor == nil, state.canTransition(to: .running) else {
            throw SpeechSessionError.alreadyRunning
        }

        isStarting = true
        defer { isStarting = false }

        guard await source.requestAudioAccess() else {
            throw AudioDeviceError.notAuthorized
        }

        guard await SpeechAuthorization.requestAccess() else {
            throw SpeechProcessorError.notAuthorized
        }

        do {
            let processor = try await makeProcessor()
            let processorTranscripts = processor.transcripts()
            broadcastTask?.cancel()
            let broadcaster = self.broadcaster

            broadcastTask = Task {
                defer {
                    Task { await broadcaster.finish()
                }
                                }
                for await transcript in processorTranscripts {
                     await broadcaster.publish(transcript)
                }

                await broadcaster.finish()
            }
            
            source.add(processor)
            processor.startProcessing()
            try source.startAudioCapture()

            self.processor = processor
            state = .running
        } catch {
            state = .failed
            throw error
        }
    }

    /// Stops capturing and finalizes the transcription pipeline.
    ///
    /// Stops the audio device (which flushes and finishes the registered
    /// processors) and unregisters the active processor. Safe to call when
    /// the session isn't running. The session can be started again afterward.
    func stop() {
        guard let processor else { return }

        source.endAudioCapture()
        source.remove(processor)

        broadcastTask?.cancel()
        broadcastTask = nil
        
        self.processor = nil

        if state.canTransition(to: .finished) {
            state = .finished
        }
    }
    
    // MARK: - Private methods
    
    private func makeProcessor() async throws -> any SpeechOutputProcessing {
        if let preparedProcessor {
            self.preparedProcessor = nil
            return preparedProcessor
        }
        
        return try await SpeechProcessorFactory.make(
            engine: engine,
            locale: locale,
            configuration: processorConfiguration
        )
    }
}
