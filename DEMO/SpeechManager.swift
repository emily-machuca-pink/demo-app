import Foundation
import Speech
import AVFoundation

final class SpeechManager {

    struct Configuration {
        var silenceThreshold: TimeInterval = 0.7
        var maxChunkDuration: TimeInterval = 2.0
        var rmsThreshold: Float = 0.015
        var minimumSpeechDuration: TimeInterval = 0.18
        var tapBufferSize: AVAudioFrameCount = 2048
    }

    let locale: Locale
    let transcriber: SpeechTranscriber
    let analyzer: SpeechAnalyzer
    let audioFormat: AVAudioFormat

    private let configuration: Configuration
    private let inputSequence: AsyncStream<AnalyzerInput>
    private let inputContinuation: AsyncStream<AnalyzerInput>.Continuation

    private let audioEngine = AVAudioEngine()
    private let processingQueue = DispatchQueue(label: "SpeechManager.audioProcessing")

    private var converter: AVAudioConverter?
    private var chunker: VADBufferManager?
    private var isRecording = false

    private var analysisTask: Task<Void, Never>?
    private var transcriptionTask: Task<Void, Never>?

    init(
        locale: Locale,
        transcriber: SpeechTranscriber,
        analyzer: SpeechAnalyzer,
        audioFormat: AVAudioFormat,
        configuration: Configuration = Configuration()
    ) {
        self.locale = locale
        self.transcriber = transcriber
        self.analyzer = analyzer
        self.audioFormat = audioFormat
        self.configuration = configuration

        let (sequence, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.inputSequence = sequence
        self.inputContinuation = continuation
    }

    static func create(
        configuration: Configuration = Configuration()
    ) async throws -> SpeechManager {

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
            audioFormat: audioFormat,
            configuration: configuration
        )
    }

    func startAnalysis() {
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

    func observeTranscription() {
        transcriptionTask = Task {
            do {
                for try await result in transcriber.results {
                    let transcript = String(result.text.characters)
                    print("TRANSCRIPT:", transcript)
                }
            } catch {
                print("Transcription error:", error)
            }
        }
    }

    func startRecording() throws {
        guard !isRecording else { return }

        try configureAudioSession()

        let inputNode = audioEngine.inputNode
        let microphoneFormat = inputNode.outputFormat(forBus: 0)

        guard let converter = AVAudioConverter(from: microphoneFormat, to: audioFormat) else {
            throw SpeechManagerError.converterUnavailable
        }

        self.converter = converter
        self.chunker = VADBufferManager(format: audioFormat, configuration: configuration)
        self.isRecording = true

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(
            onBus: 0,
            bufferSize: configuration.tapBufferSize,
            format: microphoneFormat
        ) { [weak self] buffer, _ in
            guard let self else { return }
            guard let inputCopy = Self.copyPCMBuffer(buffer) else { return }

            self.processingQueue.async { [weak self] in
                self?.processMicrophoneBuffer(inputCopy)
            }
        }

        audioEngine.prepare()
        try audioEngine.start()
    }

    func stopRecording() {
        guard isRecording else { return }

        isRecording = false
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)

        processingQueue.async { [weak self] in
            guard let self else { return }

            self.flushPendingAudio()
            self.inputContinuation.finish()

            self.converter = nil
            self.chunker = nil
        }

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func processMicrophoneBuffer(_ microphoneBuffer: AVAudioPCMBuffer) {
        guard isRecording,
              let converter,
              let convertedBuffer = convert(microphoneBuffer, using: converter)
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

    private func flushPendingAudio() {
        let remainingBuffers = chunker?.flush() ?? []
        yieldToAnalyzer(remainingBuffers)
    }

    private func yieldToAnalyzer(_ buffers: [AVAudioPCMBuffer]) {
        for buffer in buffers where buffer.frameLength > 0 {
            inputContinuation.yield(AnalyzerInput(buffer: buffer))
        }
    }

    private static func copyPCMBuffer(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(
            pcmFormat: buffer.format,
            frameCapacity: buffer.frameLength
        ) else { return nil }

        copy.frameLength = buffer.frameLength

        let sourceBuffers = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let destinationBuffers = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)

        for index in 0..<sourceBuffers.count {
            guard let sourceData = sourceBuffers[index].mData,
                  let destinationData = destinationBuffers[index].mData
            else { continue }

            destinationBuffers[index].mDataByteSize = sourceBuffers[index].mDataByteSize
            memcpy(
                destinationData,
                sourceData,
                Int(sourceBuffers[index].mDataByteSize)
            )
        }

        return copy
    }

    private func configureAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement)

        do {
            try session.setPreferredSampleRate(48_000)
        } catch {
            print("Unable to set preferred sample rate:", error)
        }

        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }
}

enum SpeechManagerError: Error {
    case converterUnavailable
}

struct AudioEnergyDetector {

    func rmsEnergy(for buffer: AVAudioPCMBuffer) -> Float {
        if let floatChannelData = buffer.floatChannelData {
            return rmsEnergy(
                samples: floatChannelData[0],
                frameLength: Int(buffer.frameLength)
            )
        }

        if let int16ChannelData = buffer.int16ChannelData {
            return rmsEnergy(
                samples: int16ChannelData[0],
                frameLength: Int(buffer.frameLength)
            )
        }

        if let int32ChannelData = buffer.int32ChannelData {
            return rmsEnergy(
                samples: int32ChannelData[0],
                frameLength: Int(buffer.frameLength)
            )
        }

        return 0
    }

    private func rmsEnergy(samples: UnsafePointer<Float>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }

        var sumOfSquares: Float = 0
        for index in 0..<frameLength {
            let sample = samples[index]
            sumOfSquares += sample * sample
        }

        return sqrt(sumOfSquares / Float(frameLength))
    }

    private func rmsEnergy(samples: UnsafePointer<Int16>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }

        var sumOfSquares: Float = 0
        for index in 0..<frameLength {
            let sample = Float(samples[index]) / Float(Int16.max)
            sumOfSquares += sample * sample
        }

        return sqrt(sumOfSquares / Float(frameLength))
    }

    private func rmsEnergy(samples: UnsafePointer<Int32>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }

        var sumOfSquares: Float = 0
        for index in 0..<frameLength {
            let sample = Float(samples[index]) / Float(Int32.max)
            sumOfSquares += sample * sample
        }

        return sqrt(sumOfSquares / Float(frameLength))
    }
}

final class VADBufferManager {

    private let format: AVAudioFormat
    private let configuration: SpeechManager.Configuration
    private let energyDetector = AudioEnergyDetector()

    private var pendingBuffers: [AVAudioPCMBuffer] = []
    private var pendingDuration: TimeInterval = 0
    private var speechDuration: TimeInterval = 0
    private var trailingSilenceDuration: TimeInterval = 0
    private var hasDetectedSpeech = false

    init(format: AVAudioFormat, configuration: SpeechManager.Configuration) {
        self.format = format
        self.configuration = configuration
    }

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

    func flush() -> [AVAudioPCMBuffer] {
        defer { reset() }

        guard hasDetectedSpeech,
              speechDuration >= configuration.minimumSpeechDuration
        else { return [] }

        return pendingBuffers
    }

    private func reset() {
        pendingBuffers.removeAll(keepingCapacity: true)
        pendingDuration = 0
        speechDuration = 0
        trailingSilenceDuration = 0
        hasDetectedSpeech = false
    }
}
