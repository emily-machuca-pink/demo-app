import Combine
import SwiftUI
import UIKit

@MainActor
final class CameraViewModel: ObservableObject {

    enum ViewState: Equatable {
        case idle
        case requestingPermission
        case ready
        case permissionDenied
        case failed(String)
    }

    @Published private(set) var state: ViewState = .idle
    @Published private(set) var capturedImage: UIImage?
    @Published private(set) var recordedVideoURL: URL?
    @Published private(set) var isCapturingPhoto = false
    @Published private(set) var isRecordingVideo = false

    let cameraService: CameraService

    init() {
        self.cameraService = CameraService()
    }

    init(cameraService: CameraService) {
        self.cameraService = cameraService
    }

    func startCamera() async {
        state = .requestingPermission

        guard await cameraService.requestPermission() else {
            state = .permissionDenied
            return
        }

        _ = await cameraService.requestAudioPermission()

        do {
            try await cameraService.configure()
            cameraService.start()
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func stopCamera() {
        isRecordingVideo = false
        cameraService.stop()
    }

    func switchCamera() async {
        do {
            try await cameraService.switchCamera()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func capturePhoto() async {
        guard !isCapturingPhoto, !isRecordingVideo else { return }

        isCapturingPhoto = true
        defer { isCapturingPhoto = false }

        do {
            capturedImage = try await cameraService.capturePhoto()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func clearCapturedImage() {
        capturedImage = nil
    }

    func toggleVideoRecording() async {
        if isRecordingVideo {
            await stopVideoRecording()
        } else {
            await startVideoRecording()
        }
    }

    func clearRecordedVideo() {
        recordedVideoURL = nil
    }

    private func startVideoRecording() async {
        guard !isRecordingVideo else { return }

        do {
            try await cameraService.startRecording()
            isRecordingVideo = true
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func stopVideoRecording() async {
        guard isRecordingVideo else { return }

        do {
            recordedVideoURL = try await cameraService.stopRecording()
            isRecordingVideo = false
        } catch {
            isRecordingVideo = false
            state = .failed(error.localizedDescription)
        }
    }
}
