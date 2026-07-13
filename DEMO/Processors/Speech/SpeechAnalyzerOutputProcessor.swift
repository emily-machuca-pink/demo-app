//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import CoreMedia
import Foundation
import Speech

/// An audio output processor that transcribes captured speech using`SpeechAnalyzer`..
///
/// `SpeechAnalyzerOutputProcessor` receives microphone buffers from an
/// `AudioBufferSource`, converts them to the analyzer's expected format, and feeds them to a
/// `SpeechAnalyzer` configured with a `SpeechTranscriber` module. Transcription results are exposed as an
/// `AsyncStream<SpeechTranscriptResult>`, allowing the rest of the app to
/// consume a framework-independent result type.
final class SpeechAnalyzerOutputProcessor: SpeechOutputProcessing {
    // MARK: - Private Properties

    private var analysisTask: Task<Void, Never>?
    private let chunker: VADBufferManager
    private let configuration: SpeechProcessorConfiguration
    private var converter: AVAudioConverter?
    private let energyDetector = AudioEnergyDetector()
    private var processedBufferCount = 0
    private let inputContinuation: AsyncStream<AnalyzerInput>.Continuation
    private let inputSequence: AsyncStream<AnalyzerInput>
    private var accumulatedTranscript = ""
    private var accumulatedSegments: [SpeechTranscriptSegment] = []
    private var transcriptionTask: Task<Void, Never>?
    private var transcriptStream: AsyncStream<SpeechTranscriptResult>?
    // MARK: - Properties

    /// The speech analyzer that drives the transcription session.
    let analyzer: SpeechAnalyzer

    /// The audio format expected by the analyzer modules.
    let audioFormat: AVAudioFormat
    /// The locale used for transcription.
    let locale: Locale

    /// The current lifecycle state of the processor.
    ///
    /// Starts as `.initialized` and transitions through `running`, `finished`,
    /// or `failed` according to the component's workflow. See `RecordingState`
    /// for the allowed transitions enforced by the state machine.
    private(set) var state = RecordingState.initialized

    /// The transcriber module that produces text results.
    let transcriber: SpeechTranscriber

    // MARK: - Initializer

    /// Creates a new speech output processor.
    ///
    /// Prefer the async `create(locale:configuration:)` factory, which downloads
    /// the required speech assets and resolves a compatible audio format.
    ///
    /// - Parameters:
    ///   - locale: The locale used for transcription.
    ///   - transcriber: The transcriber module that produces text results.
    ///   - analyzer: The speech analyzer that drives the session.
    ///   - audioFormat: The audio format expected by the analyzer modules.
    ///   - configuration: The VAD thresholds. Defaults to `SpeechProcessorConfiguration()`.
    init(
        locale: Locale,
        transcriber: SpeechTranscriber,
        analyzer: SpeechAnalyzer,
        audioFormat: AVAudioFormat,
        configuration: SpeechProcessorConfiguration = SpeechProcessorConfiguration()
    ) {
        self.analyzer = analyzer
        self.audioFormat = audioFormat
        self.chunker = VADBufferManager(format: audioFormat, configuration: configuration)
        self.configuration = configuration
        self.locale = locale
        self.transcriber = transcriber

        let (sequence, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.inputSequence = sequence
        self.inputContinuation = continuation
    }

    // MARK: - Factory

    /// Creates a fully configured speech output processor.
    ///
    /// This factory builds the transcriber for the given locale, downloads and
    /// installs the required speech assets when needed, assembles the analyzer,
    /// and resolves the best compatible audio format.
    ///
    /// - Parameters:
    ///   - locale: The locale used for transcription. Defaults to `es-MX`.
    ///   - configuration: The VAD thresholds. Defaults to `SpeechProcessorConfiguration()`.
    /// - Returns: A fully configured `SpeechAnalyzerOutputProcessor`.
    /// - Throws: A `SpeechProcessorError` if no compatible audio format is found,
    ///           or any underlying error from the asset installation request.
    static func create(
        locale: Locale = Locale(identifier: "es-MX"),
        configuration: SpeechProcessorConfiguration = SpeechProcessorConfiguration()
    ) async throws -> SpeechAnalyzerOutputProcessor {
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [.audioTimeRange]
        )

        if let request = try await AssetInventory.assetInstallationRequest(
            supporting: [transcriber]
        ) {
            try await request.downloadAndInstall()
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])

        guard let audioFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
            compatibleWith: [transcriber]
        ) else {
            throw SpeechProcessorError.audioFormatUnavailable
        }

        return SpeechAnalyzerOutputProcessor(
            locale: locale,
            transcriber: transcriber,
            analyzer: analyzer,
            audioFormat: audioFormat,
            configuration: configuration
        )
    }

    // MARK: - Instance methods

    /// Starts the analyzer session that consumes converted audio input.
    ///
    /// Call this once before audio capture begins. The session runs until
    /// `finishProcessing()` finishes the input stream.
    func startProcessing() {
        guard state.canTransition(to: .running) else { return }

        state = .running

        analysisTask = Task {
            do {
                let lastSampleTime = try await analyzer.analyzeSequence(inputSequence)

                if let lastSampleTime {
                    try await analyzer.finalizeAndFinish(through: lastSampleTime)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
            } catch {
                print("Analysis error:", error)
            }
        }
    }

    /// The stream of transcription results.
    ///
    ///Iterating over this stream produces framework-independent
    /// `SpeechTranscriptResult` values generated from the underlying
    /// `SpeechTranscriber` results.
    ///
    /// The underlying `transcriber.results` sequence supports a single iterator,
    /// so the stream and its consuming task are created once and cached; repeated
    /// calls return the same stream instead of starting a second iteration.
    ///
    /// - Returns: An `AsyncStream` of `SpeechTranscriptResult`.
    func transcripts() -> AsyncStream<SpeechTranscriptResult> {
        if let transcriptStream {
            return transcriptStream
        }

        let stream = AsyncStream { continuation in
            self.transcriptionTask = Task {
                do {
                    for try await result in self.transcriber.results {
                        if result.isFinal {
                            let text = String(result.text.characters)
                            self.accumulatedTranscript = self.accumulatedTranscript.isEmpty
                                ? text
                                : "\(self.accumulatedTranscript) \(text)"
                            self.accumulatedSegments.append(
                                contentsOf: Self.segments(from: result.text)
                            )

                            let transcript = SpeechTranscriptResult(
                                text: self.accumulatedTranscript,
                                isFinal: result.isFinal,
                                alternatives: result.alternatives.map {
                                    String($0.characters)
                                },
                                segments: self.accumulatedSegments
                            )
                            continuation.yield(transcript)
                        } else {
                            let partialText = String(result.text.characters)
                            let visibleTranscript = accumulatedTranscript.isEmpty ? partialText : "\(accumulatedTranscript) \(partialText)"
                            
                            let visibleSegments = accumulatedSegments + Self.segments(from: result.text)

                            continuation.yield(
                                SpeechTranscriptResult(
                                    text: visibleTranscript,
                                    isFinal: false,
                                    alternatives: result.alternatives.map {
                                        String($0.characters)
                                    },
                                    segments: visibleSegments
                                )
                            )
                        }
                    }
                } catch {
                    print("Transcription error:", error)
                }

                continuation.finish()
            }
        }

        transcriptStream = stream

        return stream
    }

    // MARK: - Private methods

    private func convert(_ inputBuffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter == nil {
            converter = AVAudioConverter(from: inputBuffer.format, to: audioFormat)
        }

        guard let converter else {
            print("Audio conversion error:", SpeechProcessorError.converterUnavailable)
            return nil
        }

        let inputDuration = Double(inputBuffer.frameLength) / inputBuffer.format.sampleRate
        let outputFrameCapacity = AVAudioFrameCount(
            ceil(inputDuration * audioFormat.sampleRate)
        ) + 32

        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: audioFormat,
            frameCapacity: max(outputFrameCapacity, 1)
        ) else { return nil }

        var hasProvidedInput = false
        var conversionError: NSError?

        let inputBlock: AVAudioConverterInputBlock = { _, status in
            if hasProvidedInput {
                status.pointee = .noDataNow
                return nil
            }

            hasProvidedInput = true
            status.pointee = .haveData
            return inputBuffer
        }

        converter.convert(
            to: outputBuffer,
            error: &conversionError,
            withInputFrom: inputBlock
        )

        if let conversionError {
            print("Audio conversion error:", conversionError)
            return nil
        }

        guard outputBuffer.frameLength > 0 else { return nil }
        return outputBuffer
    }

    private func yieldToAnalyzer(_ buffers: [AVAudioPCMBuffer]) {
        for buffer in buffers where buffer.frameLength > 0 {
            inputContinuation.yield(AnalyzerInput(buffer: buffer))
        }
    }

    /// Maps the `audioTimeRange`-attributed runs of a `SpeechTranscriber`
    /// result to the engine-independent `SpeechTranscriptSegment` shape.
    ///
    /// Requires the transcriber to have been created with
    /// `attributeOptions: [.audioTimeRange]` (see `create(locale:configuration:)`);
    /// without it every run's `audioTimeRange` is `nil` and this returns an
    /// empty array. Whitespace-only runs (the spaces AttributedString inserts
    /// between words) are skipped since they carry no meaningful content.
    ///
    /// `SpeechTranscriber` doesn't currently expose a per-run confidence
    /// value, so `confidence` is always `nil` here — consistent with how
    /// `SFSpeechRecognizerOutputProcessor` reports `nil` for anything it
    /// isn't actually measuring.
    private static func segments(from attributedText: AttributedString) -> [SpeechTranscriptSegment] {
        var segments: [SpeechTranscriptSegment] = []

        for run in attributedText.runs {
            let text = String(attributedText[run.range].characters)

            guard text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
                  let timeRange = run.audioTimeRange
            else { continue }

            segments.append(
                SpeechTranscriptSegment(
                    text: text,
                    timeRange: SpeechTimeRange(
                        start: timeRange.start.seconds,
                        duration: timeRange.duration.seconds
                    ),
                    confidence: nil
                )
            )
        }

        return segments
    }
}

extension SpeechAnalyzerOutputProcessor {
    // MARK: - AudioOutputProcessor

    func finishProcessing() {
        guard state.canTransition(to: .finished) else { return }

        state = .finished

        yieldToAnalyzer(chunker.flush())
        inputContinuation.finish()

        converter = nil
    }

    func process(_ buffer: AVAudioPCMBuffer, with configuration: AudioDeviceConfiguration) {
        guard state == .running,
              let convertedBuffer = convert(buffer)
        else { return }

        processedBufferCount += 1

        if processedBufferCount % 100 == 1 {
            print("SpeechAnalyzerOutputProcessor: buffer #\(processedBufferCount), RMS:", energyDetector.rmsEnergy(for: buffer))
        }

        if self.configuration.isVoiceActivityFilteringEnabled {
            yieldToAnalyzer(chunker.append(convertedBuffer))
        } else {
            inputContinuation.yield(AnalyzerInput(buffer: convertedBuffer))
        }
    }
}
