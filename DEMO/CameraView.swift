// CameraView.swift
import AVKit
import SwiftUI

struct CameraView: View {

    @StateObject private var viewModel = CameraViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            cameraContent
                .ignoresSafeArea()

            VStack {
                topBar
                Spacer()
                bottomControls
            }
            .padding()
        }
        .task {
            await viewModel.startCamera()
        }
        .onDisappear {
            viewModel.stopCamera()
        }
        .sheet(item: capturedImageBinding) { image in
            CapturedPhotoView(image: image) {
                viewModel.clearCapturedImage()
            }
        }
        .sheet(item: recordedVideoBinding) { video in
            RecordedVideoView(video: video) {
                viewModel.clearRecordedVideo()
            }
        }
    }

    @ViewBuilder
    private var cameraContent: some View {
        switch viewModel.state {
        case .idle, .requestingPermission:
            Color.black
                .overlay {
                    ProgressView()
                        .tint(.white)
                }

        case .ready:
            CameraPreviewView(session: viewModel.cameraService.session)

        case .permissionDenied:
            CameraUnavailableView(
                title: "Camera access needed",
                message: "Enable camera permission in Settings to use this feature."
            )

        case .failed(let message):
            CameraUnavailableView(
                title: "Camera unavailable",
                message: message
            )
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                if viewModel.isRecordingVideo {
                    Task {
                        await viewModel.toggleVideoRecording()
                        dismiss()
                    }
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.cameraChrome)

            Spacer()

            if viewModel.isRecordingVideo {
                HStack(spacing: 8) {
                    Circle()
                        .fill(.red)
                        .frame(width: 9, height: 9)

                    Text("REC")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(.black.opacity(0.34))
                .clipShape(Capsule())
            }

            Spacer()

            Button {
                Task { await viewModel.switchCamera() }
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.cameraChrome)
            .disabled(viewModel.state != .ready || viewModel.isRecordingVideo)
        }
    }

    private var bottomControls: some View {
        HStack {
            Spacer()

            Button {
                Task { await viewModel.capturePhoto() }
            } label: {
                Image(systemName: "camera.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(.cameraChrome)
            .disabled(viewModel.state != .ready || viewModel.isCapturingPhoto || viewModel.isRecordingVideo)
            .accessibilityLabel("Capture photo")

            Spacer()

            Button {
                Task { await viewModel.toggleVideoRecording() }
            } label: {
                ZStack {
                    Circle()
                        .stroke(.white, lineWidth: 4)
                        .frame(width: 78, height: 78)

                    if viewModel.isRecordingVideo {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(.red)
                            .frame(width: 32, height: 32)
                    } else {
                        Circle()
                            .fill(.red)
                            .frame(width: 62, height: 62)
                    }
                }
                .animation(.spring(response: 0.2, dampingFraction: 0.8), value: viewModel.isRecordingVideo)
            }
            .disabled(viewModel.state != .ready)
            .accessibilityLabel(viewModel.isRecordingVideo ? "Stop recording" : "Start recording")

            Spacer()

            Button {
                Task { await viewModel.switchCamera() }
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(.cameraChrome)
            .disabled(viewModel.state != .ready || viewModel.isRecordingVideo)
            .accessibilityLabel("Switch camera")

            Spacer()
        }
        .padding(.bottom, 24)
    }

    private var capturedImageBinding: Binding<CapturedImage?> {
        Binding {
            viewModel.capturedImage.map(CapturedImage.init)
        } set: { newValue in
            if newValue == nil {
                viewModel.clearCapturedImage()
            }
        }
    }

    private var recordedVideoBinding: Binding<RecordedVideo?> {
        Binding {
            viewModel.recordedVideoURL.map { RecordedVideo(url: $0, transcript: viewModel.transcript) }
        } set: { newValue in
            if newValue == nil {
                viewModel.clearRecordedVideo()
            }
        }
    }
}

private struct CapturedImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct RecordedVideo: Identifiable {
    let id = UUID()
    let url: URL
    let transcript: String
}

private struct CapturedPhotoView: View {

    let image: CapturedImage
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            Image(uiImage: image.image)
                .resizable()
                .scaledToFit()
                .ignoresSafeArea()

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.cameraChrome)
            .padding()
        }
    }
}

private struct RecordedVideoView: View {

    let video: RecordedVideo
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            VideoPlayer(player: AVPlayer(url: video.url))
                .ignoresSafeArea()

            if !video.transcript.isEmpty {
                VStack {
                    Spacer()
                    Text(video.transcript)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.black.opacity(0.55))
                }
                .ignoresSafeArea()
            }

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.cameraChrome)
            .padding()
        }
    }
}

private struct CameraUnavailableView: View {

    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "camera.fill")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(.white)

            Text(title)
                .font(.headline)
                .foregroundStyle(.white)

            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.72))
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}

private struct CameraChromeButtonStyle: ButtonStyle {

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(.black.opacity(configuration.isPressed ? 0.5 : 0.34))
            .clipShape(Circle())
    }
}

private extension ButtonStyle where Self == CameraChromeButtonStyle {
    static var cameraChrome: CameraChromeButtonStyle {
        CameraChromeButtonStyle()
    }
}
