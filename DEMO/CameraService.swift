// CameraService.swift
@preconcurrency import AVFoundation
import UIKit

enum CameraError: LocalizedError {
    case permissionDenied
    case noCameraAvailable
    case cannotAddInput
    case cannotAddOutput
    case captureSessionNotConfigured
    case recordingAlreadyInProgress
    case recordingNotInProgress

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Camera permission was denied."
        case .noCameraAvailable:
            return "No camera is available on this device."
        case .cannotAddInput:
            return "The camera input could not be added."
        case .cannotAddOutput:
            return "The photo output could not be added."
        case .captureSessionNotConfigured:
            return "The capture session is not configured."
        case .recordingAlreadyInProgress:
            return "A recording is already in progress."
        case .recordingNotInProgress:
            return "No recording is currently in progress."
        }
    }
}

final class CameraService: NSObject {

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "CameraService.sessionQueue")
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private let audioDataOutput = AVCaptureAudioDataOutput()
    private let audioDataOutputQueue = DispatchQueue(label: "CameraService.audioDataOutput")

    private var currentVideoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var currentPosition: AVCaptureDevice.Position = .back
    private var photoCaptureContinuation: CheckedContinuation<UIImage, Error>?
    private var videoRecordingContinuation: CheckedContinuation<URL, Error>?

    /// Se llama con cada buffer de audio en vivo mientras la sesión está corriendo.
    /// El consumidor (CameraViewModel) decide cuándo reenviarlo al SpeechManager.
    var onAudioSampleBuffer: ((CMSampleBuffer) -> Void)?

    private(set) var isConfigured = false

    func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    func requestAudioPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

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

    func start() {
        sessionQueue.async {
            guard self.isConfigured, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    func stop() {
        sessionQueue.async {
            if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            }

            guard self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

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

    func capturePhoto() async throws -> UIImage {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                guard self.isConfigured else {
                    continuation.resume(throwing: CameraError.captureSessionNotConfigured)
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

    func startRecording() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                guard self.isConfigured else {
                    continuation.resume(throwing: CameraError.captureSessionNotConfigured)
                    return
                }

                guard !self.movieOutput.isRecording else {
                    continuation.resume(throwing: CameraError.recordingAlreadyInProgress)
                    return
                }

                let fileURL = self.makeTemporaryMovieURL()
                self.movieOutput.startRecording(to: fileURL, recordingDelegate: self)

                continuation.resume(returning: ())
            }
        }
    }

    func stopRecording() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                guard self.movieOutput.isRecording else {
                    continuation.resume(throwing: CameraError.recordingNotInProgress)
                    return
                }

                self.videoRecordingContinuation = continuation
                self.movieOutput.stopRecording()
            }
        }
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
                throw CameraError.cannotAddOutput
            }

            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality

            guard session.canAddOutput(movieOutput) else {
                session.commitConfiguration()
                throw CameraError.cannotAddOutput
            }

            session.addOutput(movieOutput)

            if let connection = movieOutput.connection(with: .video),
               connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = .auto
            }

            audioDataOutput.setSampleBufferDelegate(self, queue: audioDataOutputQueue)

            guard session.canAddOutput(audioDataOutput) else {
                session.commitConfiguration()
                throw CameraError.cannotAddOutput
            }

            session.addOutput(audioDataOutput)

            session.commitConfiguration()
            isConfigured = true
        } catch {
            session.commitConfiguration()
            throw error
        }
    }

    private func setCamera(position: AVCaptureDevice.Position) throws {
        guard let device = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: position
        ) else {
            throw CameraError.noCameraAvailable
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
            throw CameraError.cannotAddInput
        }

        session.addInput(newInput)
        currentVideoInput = newInput
        currentPosition = position

        session.commitConfiguration()
    }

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

    private func makeTemporaryMovieURL() -> URL {
        let directory = FileManager.default.temporaryDirectory
        let fileName = "camera-recording-\(UUID().uuidString).mov"
        return directory.appendingPathComponent(fileName)
    }
}

extension CameraService: AVCapturePhotoCaptureDelegate {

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

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data)
        else {
            photoCaptureContinuation?.resume(throwing: CameraError.captureSessionNotConfigured)
            photoCaptureContinuation = nil
            return
        }

        photoCaptureContinuation?.resume(returning: image)
        photoCaptureContinuation = nil
    }
}

extension CameraService: AVCaptureFileOutputRecordingDelegate {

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

extension CameraService: AVCaptureAudioDataOutputSampleBufferDelegate {

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        onAudioSampleBuffer?(sampleBuffer)
    }
}
