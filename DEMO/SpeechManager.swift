// SpeechManager.swift
import Foundation
import Speech
import AVFoundation
import CoreMedia

final class SpeechManager {

    let locale: Locale
    let transcriber: SpeechTranscriber
    let analyzer: SpeechAnalyzer
    let audioFormat: AVAudioFormat

    private let inputSequence: AsyncStream<AnalyzerInput>
    private let inputContinuation: AsyncStream<AnalyzerInput>.Continuation

    private var converter: AVAudioConverter?
    private var inputAudioFormat: AVAudioFormat?

    private var isAnalyzing = false
    private var finalSampleTime: CMTime?

    private var analysisTask: Task<Void, Never>?
    private var transcriptionTask: Task<Void, Never>?

    private(set) var transcript: String = ""

    init(
        locale: Locale,
        transcriber: SpeechTranscriber,
        analyzer: SpeechAnalyzer,
        audioFormat: AVAudioFormat
    ) {
        self.locale = locale
        self.transcriber = transcriber
        self.analyzer = analyzer
        self.audioFormat = audioFormat

        let (sequence, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.inputSequence = sequence
        self.inputContinuation = continuation
    }

    static func create() async throws -> SpeechManager {

        let locale = Locale(identifier: "es-MX")

        let transcriber = SpeechTranscriber(
            locale: locale,
            preset: .transcription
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
            fatalError("No compatible audio format found")
        }

        return SpeechManager(
            locale: locale,
            transcriber: transcriber,
            analyzer: analyzer,
            audioFormat: audioFormat
        )
    }

    /// Debe llamarse justo cuando comienza la grabación de video.
    func startAnalyzing() throws {
        guard !isAnalyzing else { return }

        isAnalyzing = true
        transcript = ""
        finalSampleTime = nil
        converter = nil
        inputAudioFormat = nil

        transcriptionTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await result in self.transcriber.results {
                    self.transcript = String(result.text.characters)
                }
            } catch {
                print("Transcription error:", error)
            }
        }

        analysisTask = Task { [weak self] in
            guard let self else { return }
            do {
                let lastSampleTime = try await self.analyzer.analyzeSequence(self.inputSequence)
                self.finalSampleTime = lastSampleTime
            } catch {
                print("Analysis error:", error)
            }
        }
    }

    /// Debe llamarse justo cuando se detiene la grabación de video.
    /// Devuelve la transcripción final.
    @discardableResult
    func stopAnalyzing() async -> String {
        guard isAnalyzing else { return transcript }
        isAnalyzing = false

        inputContinuation.finish()

        await analysisTask?.value

        if let finalSampleTime {
            try? await analyzer.finalizeAndFinish(through: finalSampleTime)
        } else {
            await analyzer.cancelAndFinishNow()
        }

        await transcriptionTask?.value

        analysisTask = nil
        transcriptionTask = nil
        converter = nil
        inputAudioFormat = nil

        return transcript
    }

    /// Alimenta al analizador con audio proveniente de la grabación de video.
    func processAudioSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard isAnalyzing,
              let inputBuffer = Self.makePCMBuffer(from: sampleBuffer)
        else { return }

        if converter == nil || inputAudioFormat != inputBuffer.format {
            inputAudioFormat = inputBuffer.format
            converter = AVAudioConverter(from: inputBuffer.format, to: audioFormat)
        }

        guard let converter,
              let convertedBuffer = convert(inputBuffer, using: converter)
        else { return }

        inputContinuation.yield(AnalyzerInput(buffer: convertedBuffer))
    }

    private func convert(
        _ inputBuffer: AVAudioPCMBuffer,
        using converter: AVAudioConverter
    ) -> AVAudioPCMBuffer? {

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

    private static func makePCMBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard CMSampleBufferDataIsReady(sampleBuffer),
              let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let streamBasicDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription),
              let audioFormat = AVAudioFormat(streamDescription: streamBasicDescription)
        else { return nil }

        let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))

        guard frameCount > 0,
              let pcmBuffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frameCount)
        else { return nil }

        pcmBuffer.frameLength = frameCount

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(frameCount),
            into: pcmBuffer.mutableAudioBufferList
        )

        guard status == noErr else { return nil }

        return pcmBuffer
    }
}
