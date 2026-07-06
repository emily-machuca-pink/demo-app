//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import Foundation

/// Protocol defining the interface for processing captured audio buffers.
///
/// The `AudioOutputProcessor` protocol provides a standardized way to consume
/// microphone PCM buffers. Implementers can transcribe, analyze, encode, or
/// otherwise transform incoming audio data. This protocol is designed to be
/// flexible and extensible, allowing different processing strategies while
/// maintaining a consistent interface with the capture device.
protocol AudioOutputProcessor: AnyObject {
    /// Notifies the processor that capture ended and no more buffers will arrive.
    ///
    /// Implementations should flush any pending work and finalize their pipelines.
    func finishProcessing()

    /// Processes a captured audio buffer using the specified configuration.
    ///
    /// This method is invoked off the main thread, on the device's processing
    /// queue, once per microphone tap callback while the device is running.
    ///
    /// - Parameters:
    ///   - buffer: The captured PCM audio buffer, in the microphone's native format.
    ///   - configuration: The audio configuration the device was capturing with.
    func process(_ buffer: AVAudioPCMBuffer, with configuration: AudioDeviceConfiguration)
}

/// A concrete audio capture device that manages the microphone lifecycle.
///
/// This class owns an `AVAudioEngine`, validates authorization, configures the
/// shared `AVAudioSession`, and forwards captured buffers to the registered
/// `AudioOutputProcessor` instances while tracking a simple lifecycle state machine.
class AudioDevice: NSObject {
    // MARK: - Private Properties

    private let audioEngine = AVAudioEngine()
    private var isSessionConfigured = false
    private var processors: [ObjectIdentifier: any AudioOutputProcessor] = [:]
    private let queue = DispatchQueue(label: "demo.audio.device.queue")

    // MARK: - Properties

    /// Holds options such as session mode, preferred sample rate, and tap buffer
    /// size that guide how the capture pipeline is configured. This instance is
    /// created with sensible defaults and may be updated before capture starts.
    let configuration: AudioDeviceConfiguration

    /// The current lifecycle state of the audio device.
    ///
    /// Starts as `.initialized` and transitions through `running`, `finished`, or
    /// `failed` according to the component's workflow. See `RecordingState` for
    /// the allowed transitions enforced by the state machine.
    private(set) var state = RecordingState.initialized

    // MARK: - Computed Properties

    /// The current authorization status for microphone capture permissions.
    ///
    /// This computed property provides a convenient way to check whether the app
    /// has permission to access the device's microphone.
    var authorizationStatus: AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .audio)
    }

    // MARK: - Initializer

    /// Creates a new instance of the `AudioDevice`.
    ///
    /// Marked `nonisolated` so the device can be created from any context;
    /// it only assigns stored properties.
    ///
    /// - Parameter configuration: The capture configuration. Defaults to `AudioDeviceConfiguration()`.
    nonisolated init(configuration: AudioDeviceConfiguration = AudioDeviceConfiguration()) {
        self.configuration = configuration
    }

    // MARK: - Device

    /// Configures and activates the shared audio session using the device configuration.
    ///
    /// Idempotent — safe to call ahead of time (for example, before an
    /// `AVCaptureSession` starts) so the session is never reconfigured
    /// mid-capture. `startCapturing()` calls it automatically when needed.
    ///
    /// - Throws: Any error from activating the shared `AVAudioSession`.
    func configureSessionIfNeeded() throws {
        guard !isSessionConfigured else { return }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(configuration.category, mode: configuration.mode, options: configuration.options)

        do {
            try session.setPreferredSampleRate(configuration.preferredSampleRate)
        } catch {
            print("Unable to set preferred sample rate:", error)
        }

        try session.setActive(true, options: .notifyOthersOnDeactivation)

        isSessionConfigured = true
    }

    /// Stops capture for this device and finalizes the registered processors.
    ///
    /// Stops the audio engine, removes the microphone tap, notifies every
    /// registered processor through `finishProcessing()`, and deactivates the
    /// shared audio session.
    func endCapturing() {
        guard state.canTransition(to: .finished) else { return }

        state = .finished

        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)

        queue.async { [weak self] in
            guard let self else { return }

            self.processors.values.forEach { $0.finishProcessing() }
        }

        if configuration.deactivatesSessionOnEnd {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            isSessionConfigured = false
        }
    }

    /// Configures the audio session and starts capturing microphone audio.
    ///
    /// Validates authorization, activates the shared `AVAudioSession` using the
    /// device configuration, installs a tap on the input node, and starts the
    /// audio engine. Captured buffers are copied and forwarded to the registered
    /// processors on the device's processing queue.
    ///
    /// - Throws: An `AudioDeviceError` if authorization is missing or the engine cannot start.
    func startCapturing() throws {
        guard state.canTransition(to: .running) else { return }

        guard authorizationStatus == .authorized else {
            state = .failed
            throw AudioDeviceError.notAuthorized
        }

        try configureSessionIfNeeded()

        let inputNode = audioEngine.inputNode
        if configuration.isVoiceProcessingEnabled, configuration.category == .playAndRecord {
            do {
                try inputNode.setVoiceProcessingEnabled(true)
            } catch {
                print("AudioDevice: unable to enable voice processing:", error)
            }
        }

        let microphoneFormat = inputNode.outputFormat(forBus: 0)

        guard microphoneFormat.sampleRate > 0, microphoneFormat.channelCount > 0 else {
            state = .failed
            throw AudioDeviceError.invalidInputFormat
        }

        print("AudioDevice: capturing with format", microphoneFormat)

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(
            onBus: 0,
            bufferSize: configuration.tapBufferSize,
            format: microphoneFormat
        ) { [weak self] buffer, _ in
            guard let self else { return }
            guard let bufferCopy = Self.copyPCMBuffer(buffer) else { return }

            self.queue.async { [weak self] in
                self?.forwardToProcessors(bufferCopy)
            }
        }

        audioEngine.prepare()

        do {
            try audioEngine.start()
        } catch {
            state = .failed
            throw AudioDeviceError.cannotStartEngine
        }

        state = .running
    }

    // MARK: - Instance methods

    /// Registers a processor by its reference identity.
    ///
    /// Stores the processor in the internal registry keyed by `ObjectIdentifier(processor)`,
    /// ensuring one entry per instance. Adding the same instance again replaces the
    /// existing entry. Requires `AudioOutputProcessor` to be class-bound so it has
    /// stable reference identity.
    ///
    /// - Parameter processor: The processor instance to register.
    func add(_ processor: any AudioOutputProcessor) {
        queue.async { [weak self] in
            self?.processors[ObjectIdentifier(processor)] = processor
        }
    }

    /// Requests microphone (audio) permission from the user.
    ///
    /// Presents the system authorization dialog if the status is `.notDetermined`.
    ///
    /// - Returns: `true` if access is granted; otherwise, `false`.
    @discardableResult
    func requestAccess() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Unregisters a processor by its reference identity.
    ///
    /// Removes the entry keyed by `ObjectIdentifier(processor)`. If no matching
    /// instance is registered, this is a no-op. Identity is based on the processor's
    /// object reference, not value equality.
    ///
    /// - Parameter processor: The processor instance to remove.
    func remove(_ processor: any AudioOutputProcessor) {
        queue.async { [weak self] in
            self?.processors.removeValue(forKey: ObjectIdentifier(processor))
        }
    }

    // MARK: - Private methods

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

    private func forwardToProcessors(_ buffer: AVAudioPCMBuffer) {
        guard state == .running else { return }

        processors.values.forEach { $0.process(buffer, with: configuration) }
    }
}

extension AudioDevice: AudioBufferSource {
    /// Configures and activates the shared audio session for capture.
    func configureAudioSessionIfNeeded() throws {
        try configureSessionIfNeeded()
    }

    /// Stops the audio engine and finalizes the registered processors.
    func endAudioCapture() {
        endCapturing()
    }

    /// Requests microphone permission from the user.
    func requestAudioAccess() async -> Bool {
        await requestAccess()
    }

    /// Starts the audio engine and begins forwarding captured buffers.
    func startAudioCapture() throws {
        try startCapturing()
    }
}
