//
// Copyright © 2026 Pink Tech. All rights reserved.
//

@preconcurrency import AVFoundation
import UIKit

/// A concrete video capture device that configures inputs/outputs and manages lifecycle.
///
/// This class owns the `AVCaptureSession` together with its photo and movie outputs.
/// It validates authorization, attaches/detaches camera and microphone inputs, and
/// exposes async/await APIs for photo capture and video recording built on top of
/// the AVFoundation delegate callbacks.
class VideoDevice: NSObject {
    // MARK: - Private Properties

    private let audioDataOutput = AVCaptureAudioDataOutput()
    private var audioInput: AVCaptureDeviceInput?
    private let audioProcessingQueue = DispatchQueue(label: "com.pinktech.demo.video.device.audio.queue")
    private var audioProcessors: [ObjectIdentifier: any AudioOutputProcessor] = [:]
    private var currentPosition = AVCaptureDevice.Position.back
    private var currentVideoInput: AVCaptureDeviceInput?
    private var isAudioOutputAttached = false
    private var isForwardingAudio = false
    private let movieOutput = AVCaptureMovieFileOutput()
    private var photoCaptureContinuation: CheckedContinuation<UIImage, Error>?
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.pinktech.demo.video.device.queue")
    private var videoRecordingContinuation: CheckedContinuation<URL, Error>?

    // MARK: - Properties

    /// Indicates whether the video device is ready for capture operations.
    ///
    /// This property tracks the initialization state of the video device, determining
    /// whether it has been properly configured and is ready to perform capture operations.
    private(set) var isConfigured = false

    /// The core capture session that coordinates all media capture operations.
    ///
    /// This property provides access to the main `AVCaptureSession` that serves as
    /// the central coordinator for all media capture operations. The session manages
    /// the lifecycle of audio and video inputs/outputs and provides the foundation
    /// for the preview layer and synchronized media capture.
    let session = AVCaptureSession()

    // MARK: - Computed Properties

    /// The current authorization status for video capture permissions.
    ///
    /// This computed property provides a convenient way to check whether the app
    /// has permission to access the device's camera.
    var authorizationStatus: AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    // MARK: - Initializer

    /// Creates a new instance of the `VideoDevice`.
    ///
    /// Marked `nonisolated` so the device can be created from any context,
    /// such as a view model's nonisolated initializer.
    nonisolated override init() {
        super.init()
    }

    // MARK: - Device

    /// Configures the device inputs and outputs if needed.
    ///
    /// This function sets up the capture session with the camera input, an optional
    /// microphone input, and the photo/movie outputs. It is safe to call multiple
    /// times; configuration only runs once.
    ///
    /// - Throws: A `VideoDeviceError` if the session cannot be configured.
    func configure() async throws {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                do {
                    try self.configureSessionIfNeeded()

                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Stops the capture session, ending any in-flight recording first.
    func endCapturing() {
        sessionQueue.async {
            if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            }

            guard self.session.isRunning else { return }

            self.session.stopRunning()
        }
    }

    /// Starts the capture session if it is configured and not already running.
    func startCapturing() {
        sessionQueue.async {
            guard self.isConfigured, !self.session.isRunning else { return }

            self.session.startRunning()
        }
    }

    // MARK: - Instance methods

    /// Captures a still photo from the current camera.
    ///
    /// - Returns: The captured image.
    /// - Throws: A `VideoDeviceError` if the session isn't configured, or any
    ///           underlying AVFoundation error if the capture fails.
    func capturePhoto() async throws -> UIImage {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                guard self.isConfigured else {
                    continuation.resume(throwing: VideoDeviceError.needsConfiguration)

                    return
                }

                self.photoCaptureContinuation = continuation

                let settings = AVCapturePhotoSettings()
                if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                    settings.flashMode = .off
                }

                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    /// Requests camera (video) permission from the user.
    ///
    /// Presents the system authorization dialog if the status is `.notDetermined`.
    ///
    /// - Returns: `true` if access is granted; otherwise, `false`.
    @discardableResult
    func requestAccess() async -> Bool {
        switch authorizationStatus {
        case .authorized:
            true

        case .notDetermined:
            await AVCaptureDevice.requestAccess(for: .video)

        default:
            false
        }
    }

    /// Requests microphone (audio) permission from the user, used for video recordings.
    ///
    /// Presents the system authorization dialog if the status is `.notDetermined`.
    ///
    /// - Returns: `true` if access is granted; otherwise, `false`.
    @discardableResult
    func requestAudioAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            true

        case .notDetermined:
            await AVCaptureDevice.requestAccess(for: .audio)

        default:
            false
        }
    }

    /// Starts recording a video to a temporary file.
    ///
    /// - Throws: A `VideoDeviceError` if the session isn't configured or a
    ///           recording is already in progress.
    func startRecording() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                guard self.isConfigured else {
                    continuation.resume(throwing: VideoDeviceError.needsConfiguration)

                    return
                }

                guard !self.movieOutput.isRecording else {
                    continuation.resume(throwing: VideoDeviceError.recordingAlreadyInProgress)

                    return
                }

                let fileURL = self.makeTemporaryMovieURL()

                self.movieOutput.startRecording(to: fileURL, recordingDelegate: self)

                continuation.resume(returning: ())
            }
        }
    }

    /// Stops the in-flight video recording.
    ///
    /// - Returns: The URL of the recorded movie file.
    /// - Throws: A `VideoDeviceError` if no recording is in progress, or any
    ///           underlying AVFoundation error if finishing the file fails.
    func stopRecording() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                guard self.movieOutput.isRecording else {
                    continuation.resume(throwing: VideoDeviceError.recordingNotInProgress)

                    return
                }

                self.videoRecordingContinuation = continuation
                self.movieOutput.stopRecording()
            }
        }
    }

    /// Switches between the front and back cameras.
    ///
    /// - Throws: A `VideoDeviceError` if the target camera is unavailable or
    ///           its input cannot be added to the session.
    func switchCamera() async throws {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                do {
                    let nextPosition: AVCaptureDevice.Position = self.currentPosition == .back ? .front : .back

                    try self.setCamera(position: nextPosition)

                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Private methods

    private func addAudioInputIfAvailable() {
        guard audioInput == nil,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let audioDevice = AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: audioDevice),
              session.canAddInput(input)
        else { return }

        session.addInput(input)
        audioInput = input
    }

    private func configureSessionIfNeeded() throws {
        guard !isConfigured else { return }

        session.beginConfiguration()
        session.sessionPreset = .high

        do {
            try setCamera(position: currentPosition)

            addAudioInputIfAvailable()

            guard session.canAddOutput(photoOutput) else {
                session.commitConfiguration()
                throw VideoDeviceError.cannotAddOutput
            }

            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality

            guard session.canAddOutput(movieOutput) else {
                session.commitConfiguration()
                throw VideoDeviceError.cannotAddOutput
            }

            session.addOutput(movieOutput)

            if let connection = movieOutput.connection(with: .video),
               connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = .auto
            }

            // Audio data output feeding the live transcription pipeline. The
            // speech processors receive the same microphone samples the movie
            // recording uses, avoiding any contention over the microphone.
            if session.canAddOutput(audioDataOutput) {
                session.addOutput(audioDataOutput)
                audioDataOutput.setSampleBufferDelegate(self, queue: audioProcessingQueue)
                isAudioOutputAttached = true
            } else {
                print("VideoDevice: audio data output not supported alongside the movie output; live transcription unavailable")
            }

            session.commitConfiguration()
            isConfigured = true
        } catch {
            session.commitConfiguration()
            throw error
        }
    }

    private func makeTemporaryMovieURL() -> URL {
        let directory = FileManager.default.temporaryDirectory
        let fileName = "camera-recording-\(UUID().uuidString).mov"
        return directory.appendingPathComponent(fileName)
    }

    private func setCamera(position: AVCaptureDevice.Position) throws {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            throw VideoDeviceError.captureDeviceNotFound
        }

        let newInput = try AVCaptureDeviceInput(device: device)

        session.beginConfiguration()

        if let currentVideoInput {
            session.removeInput(currentVideoInput)
        }

        guard session.canAddInput(newInput) else {
            if let currentVideoInput {
                session.addInput(currentVideoInput)
            }

            session.commitConfiguration()
            throw VideoDeviceError.cannotAddInput
        }

        session.addInput(newInput)
        currentVideoInput = newInput
        currentPosition = position

        session.commitConfiguration()
    }
}

extension VideoDevice: AudioBufferSource {
    // MARK: - AudioBufferSource

    /// Registers a processor to receive the capture session's audio buffers.
    func add(_ processor: any AudioOutputProcessor) {
        audioProcessingQueue.async {
            self.audioProcessors[ObjectIdentifier(processor)] = processor
        }
    }

    /// The capture session manages the shared audio session automatically,
    /// so there is nothing to configure here.
    func configureAudioSessionIfNeeded() throws {}

    /// Stops forwarding audio buffers and finalizes the registered processors.
    func endAudioCapture() {
        audioProcessingQueue.async {
            self.isForwardingAudio = false
            self.audioProcessors.values.forEach { $0.finishProcessing() }
        }
    }

    /// Unregisters a previously added processor.
    func remove(_ processor: any AudioOutputProcessor) {
        audioProcessingQueue.async {
            self.audioProcessors.removeValue(forKey: ObjectIdentifier(processor))
        }
    }

    /// Starts forwarding the capture session's audio buffers to the processors.
    ///
    /// - Throws: `VideoDeviceError.cannotAddOutput` when the audio data output
    ///           could not be attached to the session.
    func startAudioCapture() throws {
        guard isAudioOutputAttached else {
            throw VideoDeviceError.cannotAddOutput
        }

        audioProcessingQueue.async {
            self.isForwardingAudio = true
        }
    }
}

extension VideoDevice: AVCaptureAudioDataOutputSampleBufferDelegate {
    // MARK: - AVCaptureAudioDataOutputSampleBufferDelegate

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard output === audioDataOutput,
              isForwardingAudio,
              let pcmBuffer = sampleBuffer.makePCMBuffer()
        else { return }

        let configuration = AudioDeviceConfiguration()
        audioProcessors.values.forEach { $0.process(pcmBuffer, with: configuration) }
    }
}

extension VideoDevice: AVCapturePhotoCaptureDelegate {
    // MARK: - AVCapturePhotoCaptureDelegate

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            photoCaptureContinuation?.resume(throwing: error)
            photoCaptureContinuation = nil
            return
        }

        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
            photoCaptureContinuation?.resume(throwing: VideoDeviceError.needsConfiguration)
            photoCaptureContinuation = nil
            return
        }

        photoCaptureContinuation?.resume(returning: image)
        photoCaptureContinuation = nil
    }
}

extension VideoDevice: AVCaptureFileOutputRecordingDelegate {
    // MARK: - AVCaptureFileOutputRecordingDelegate

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        if let error {
            videoRecordingContinuation?.resume(throwing: error)
            videoRecordingContinuation = nil
            return
        }

        videoRecordingContinuation?.resume(returning: outputFileURL)
        videoRecordingContinuation = nil
    }
}
