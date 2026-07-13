import AVFoundation
import Foundation
import Speech

final class SFSpeechRecognizerOutputProcessor: SpeechOutputProcessing {

    // MARK: - Private Properties

    private let recognizer: SFSpeechRecognizer
    private let request: SFSpeechAudioBufferRecognitionRequest

    private var recognitionTask: SFSpeechRecognitionTask?

    private var transcriptStream: AsyncStream<SpeechTranscriptResult>?
    private var continuation: AsyncStream<SpeechTranscriptResult>.Continuation?

    // MARK: - Properties

    private(set) var state = RecordingState.initialized

    let locale: Locale

    // MARK: - Initializer

    private init(
        locale: Locale,
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest
    ) {
        self.locale = locale
        self.recognizer = recognizer
        self.request = request
    }

    // MARK: - Factory

    static func create(
        locale: Locale = Locale(identifier: "es-MX")
    ) throws -> SFSpeechRecognizerOutputProcessor {

        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw SpeechProcessorError.unsupportedRecognizer
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true

        return SFSpeechRecognizerOutputProcessor(
            locale: locale,
            recognizer: recognizer,
            request: request
        )
    }

    // MARK: - SpeechOutputProcessing

    func startProcessing() {

        guard state.canTransition(to: .running) else {
            return
        }

        guard recognizer.isAvailable else {
            state = .failed
            continuation?.finish()
            return
        }

        state = .running

        recognitionTask = recognizer.recognitionTask(
            with: request
        ) { [weak self] result, error in

            guard let self else { return }

            if let error {
                print("Speech recognition error:", error)

                self.continuation?.finish()
                self.cleanup()

                return
            }

            guard let result else {
                return
            }

            let transcript = SpeechTranscriptResult(
                text: result.bestTranscription.formattedString,
                isFinal: result.isFinal,
                alternatives: Array(
                    result.transcriptions
                        .dropFirst()
                        .map(\.formattedString)
                ),
                segments: Self.segments(from: result)
            )

            self.continuation?.yield(transcript)

            if result.isFinal {
                self.state = .finished
                self.continuation?.finish()
                self.cleanup()
            }
        }
    }

    func transcripts() -> AsyncStream<SpeechTranscriptResult> {

        if let transcriptStream {
            return transcriptStream
        }

        let stream = AsyncStream<SpeechTranscriptResult> { continuation in
            self.continuation = continuation
        }

        transcriptStream = stream

        return stream
    }

    // MARK: - AudioOutputProcessor

    func process(
        _ buffer: AVAudioPCMBuffer,
        with configuration: AudioDeviceConfiguration
    ) {

        guard state == .running else {
            return
        }
        
        request.append(buffer)
    }

    func finishProcessing() {

        guard state.canTransition(to: .finished) else {
            return
        }
        request.endAudio()
    }

    // MARK: - Private

    private func cleanup() {
        recognitionTask = nil
        continuation = nil
    }

    /// Maps `SFTranscriptionSegment`s to the engine-independent
    /// `SpeechTranscriptSegment` shape.
    ///
    /// `SFSpeechRecognizer` reports `timestamp`/`duration` for every result,
    /// but `confidence` is only meaningful once `result.isFinal` is `true`
    /// (it reads `0` on interim results), so it's surfaced as `nil` until then
    /// to avoid consumers mistaking "not yet known" for "zero confidence".
    private static func segments(from result: SFSpeechRecognitionResult) -> [SpeechTranscriptSegment] {
        result.bestTranscription.segments.map { segment in
            SpeechTranscriptSegment(
                text: segment.substring,
                timeRange: SpeechTimeRange(
                    start: segment.timestamp,
                    duration: segment.duration
                ),
                confidence: result.isFinal ? Double(segment.confidence) : nil
            )
        }
    }
}
