import AVFoundation
import Foundation
import Speech

final class SFSpeechRecognizerOutputProcessor: SpeechOutputProcessing {

    // MARK: - Private Properties

    private let recognizer: SFSpeechRecognizer
    private let stateActor = SpeechRecognitionStateActor()

    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    private var transcriptStream: AsyncStream<SpeechTranscriptResult>?
    private var transcriptContinuation: AsyncStream<SpeechTranscriptResult>.Continuation?

    private var bufferStream: AsyncStream<AVAudioPCMBuffer>?
    private var bufferContinuation: AsyncStream<AVAudioPCMBuffer>.Continuation?
    private let maxChunkDuration: TimeInterval = 50.0

    // MARK: - Properties

    private(set) var state = RecordingState.initialized

    let locale: Locale

    // MARK: - Initializer

    private init(
        locale: Locale,
        recognizer: SFSpeechRecognizer
    ) {
        self.locale = locale
        self.recognizer = recognizer
    }

    // MARK: - Factory

    static func create(
        locale: Locale = Locale(identifier: "es-MX")
    ) throws -> SFSpeechRecognizerOutputProcessor {

        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw NSError(domain: "SpeechProcessorError", code: 0)
        }

        return SFSpeechRecognizerOutputProcessor(
            locale: locale,
            recognizer: recognizer
        )
    }

    // MARK: - SpeechOutputProcessing

    func startProcessing() {
        guard state.canTransition(to: .running) else { return }

        guard recognizer.isAvailable else {
            state = .failed
            transcriptContinuation?.finish()
            return
        }

        state = .running

        var bContinuation: AsyncStream<AVAudioPCMBuffer>.Continuation!
        let bStream = AsyncStream<AVAudioPCMBuffer> { cont in
            bContinuation = cont
        }
        self.bufferStream = bStream
        self.bufferContinuation = bContinuation

        Task {
            do {
                try await processBuffers(from: bStream)

                let currentChunkDuration = await stateActor.getCurrentChunkDuration()
                if currentChunkDuration > 0 {
                    request?.endAudio()
                    try await waitForChunkToFinish()
                } else {
                    request?.endAudio()
                }

                completeProcessing(successfully: true)

            } catch {
                print("Speech recognition chunk processing error:", error)
                completeProcessing(successfully: false)
            }
        }
    }

    func transcripts() -> AsyncStream<SpeechTranscriptResult> {
        if let transcriptStream {
            return transcriptStream
        }

        let stream = AsyncStream<SpeechTranscriptResult> { continuation in
            self.transcriptContinuation = continuation
        }

        transcriptStream = stream
        return stream
    }

    // MARK: - AudioOutputProcessor

    func process(
        _ buffer: AVAudioPCMBuffer,
        with configuration: AudioDeviceConfiguration
    ) {
        guard state == .running else { return }
        bufferContinuation?.yield(buffer)
    }

    func finishProcessing() {
        guard state.canTransition(to: .finished) else { return }
        bufferContinuation?.finish()
    }

    // MARK: - Private (Chunking Logic)

    private func processBuffers(from stream: AsyncStream<AVAudioPCMBuffer>) async throws {
        try startNewRecognitionChunk()

        for await buffer in stream {
            guard state == .running else { break }

            let duration = Double(buffer.frameLength) / buffer.format.sampleRate
            let currentChunkDuration = await stateActor.getCurrentChunkDuration()

            if currentChunkDuration + duration >= maxChunkDuration {
                request?.endAudio()
                try await waitForChunkToFinish()

                await stateActor.resetCurrentChunkDuration()

                try startNewRecognitionChunk()
            }

            request?.append(buffer)

            await stateActor.incrementCurrentChunkDuration(by: duration)
        }
    }

    private func startNewRecognitionChunk() throws {
        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        self.request = newRequest

        self.recognitionTask = recognizer.recognitionTask(with: newRequest) { [weak self] result, error in
            self?.handleRecognition(result: result, error: error)
        }
    }

    private func handleRecognition(result: SFSpeechRecognitionResult?, error: Error?) {
        if let error = error {
            let nsError = error as NSError
            if nsError.domain == "kAFAssistantErrorDomain" && nsError.code == 1110 {
                resumeChunk(with: nil)
            } else {
                resumeChunk(with: error)
            }
            return
        }

        guard let result = result else { return }

        Task {
            let (prefixText, prevSegments, offset) = await stateActor.getStateValues()

            let currentText = result.bestTranscription.formattedString
            
            let combinedText = [prefixText, currentText]
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            let adjustedSegments = Self.segments(from: result, offset: offset)
            let combinedSegments = prevSegments + adjustedSegments

            let transcript = SpeechTranscriptResult(
                text: combinedText,
                isFinal: false,
                alternatives: Array(
                    result.transcriptions
                        .dropFirst()
                        .map(\.formattedString)
                ),
                segments: combinedSegments
            )

            transcriptContinuation?.yield(transcript)

            if result.isFinal {
                await stateActor.savePreviousChunk(text: combinedText, segments: combinedSegments)
                resumeChunk(with: nil)
            }
        }
    }

    // MARK: - Synchronización asíncrona

    private func waitForChunkToFinish() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Task {
                await stateActor.setChunkContinuation(continuation)
            }
        }
    }

    private func resumeChunk(with error: Error?) {
        Task {
            let cont = await stateActor.getAndClearChunkContinuation()

            if let error = error {
                cont?.resume(throwing: error)
            } else {
                cont?.resume()
            }
        }
    }

    // MARK: - Cleanup y Cierre Final

    private func completeProcessing(successfully: Bool) {
        Task {
            let (finalText, finalSegments) = await stateActor.getFinalState()

            let finalTranscript = SpeechTranscriptResult(
                text: finalText,
                isFinal: true,
                alternatives: [],
                segments: finalSegments
            )

            transcriptContinuation?.yield(finalTranscript)

            state = successfully ? .finished : .failed
            transcriptContinuation?.finish()
            cleanup()
        }
    }

    private func cleanup() {
        recognitionTask = nil
        request = nil
        bufferContinuation = nil
        transcriptContinuation = nil
    }

    private static func segments(
        from result: SFSpeechRecognitionResult,
        offset: TimeInterval
    ) -> [SpeechTranscriptSegment] {
        result.bestTranscription.segments.map { segment in
            SpeechTranscriptSegment(
                text: segment.substring,
                timeRange: SpeechTimeRange(
                    start: segment.timestamp + offset,
                    duration: segment.duration
                ),
                confidence: result.isFinal ? Double(segment.confidence) : nil
            )
        }
    }
}
