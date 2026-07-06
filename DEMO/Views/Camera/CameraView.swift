//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// The main camera view that displays the video preview and camera controls.
///
/// This view provides a complete camera interface with video preview, capture
/// controls, a recording indicator, and a live transcription overlay while
/// recording. The shared `CameraViewModel` is injected into the environment
/// so the toolbar, top bar, and buttons can drive the camera directly.
struct CameraView: View {
    // MARK: - StateObject Properties

    @StateObject var viewModel: CameraViewModel

    // MARK: - Computed Properties
    
    private var mediaItems: Binding<Media?> {
        Binding {
            viewModel.capturedMedia
        } set: { newValue in
            if newValue == nil {
                viewModel.clearCapturedMedia()
            }
        }
    }

    // MARK: - Body

    var body: some View {
        content
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                TopBar()
                    .padding()
            }
            .overlay(alignment: .bottom) {
                TranscriptOverlay()
                
                ToolBar()
            }
            .task {
                await viewModel.startCamera()
            }
            .onDisappear {
                viewModel.stopCamera()
            }
            .sheet(item: mediaItems) { media in
                GalleryView(
                    media: media,
                    onClose: { viewModel.clearCapturedMedia() }
                )
            }
            .environmentObject(viewModel)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .initial, .requestingPermission:
            Color.black
                .overlay {
                    ProgressView()
                        .tint(.white)
                }

        case .initialized:
            CameraPreviewView(session: viewModel.session)

        case .permissionDenied:
            PermissionView(
                message: "Enable camera permission in Settings to use this feature.",
                title: "Camera access needed"
            )

        case .failed(let message):
            PermissionView(
                message: message,
                title: "Camera unavailable"
            )
        }
    }
    
    // MARK: - Initializer
    
    /// Creates a new camera view.
    ///
    /// - Parameter viewModel: The view model driving the screen. Defaults to a new `CameraViewModel`.
    init(viewModel: CameraViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }
}

private struct ToolBar: View {
    // MARK: - EnvironmentObject Properties

    @EnvironmentObject var viewModel: CameraViewModel

    // MARK: - Body

    var body: some View {
        HStack {
            Spacer()

            RecordButton()

            Spacer()

            makeSwitchCameraButton()

            Spacer()
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Private methods

    private func makeSwitchCameraButton() -> some View {
        CircleButton {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
                .font(.system(size: 21, weight: .semibold))
                .frame(width: 52, height: 52)
        } action: {
            Task { await viewModel.switchCamera() }
        }
        .disabled(viewModel.state != .initialized || viewModel.isRecordingVideo)
        .accessibilityLabel("Switch camera")
    }
}

private struct TopBar: View {
    // MARK: - Environment Properties

    @Environment(\.dismiss) private var dismiss

    // MARK: - EnvironmentObject Properties

    @EnvironmentObject var viewModel: CameraViewModel

    // MARK: - Body

    var body: some View {
        HStack {
            makeCloseButton()

            Spacer()

            if viewModel.isRecordingVideo {
                RecordingIndicatorView()
            }

            Spacer()
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Private methods

    private func makeCloseButton() -> some View {
        CircleButton {
            Image(systemName: "xmark")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
        } action: {
            if viewModel.isRecordingVideo {
                Task {
                    await viewModel.toggleVideoRecording()
                    dismiss()
                }
            } else {
                dismiss()
            }
        }
        .accessibilityLabel("Close camera")
    }
}

private struct TranscriptOverlay: View {
    // MARK: - EnvironmentObject Properties

    @EnvironmentObject var viewModel: CameraViewModel

    // MARK: - Body

    var body: some View {
        if viewModel.isRecordingVideo, !viewModel.transcript.isEmpty {
            ScrollViewReader { proxy in
                ScrollView {
                    Text(viewModel.transcript)
                        .font(.callout)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id("transcript")
                }
                .frame(maxHeight: 96)
                .padding(10)
                .background(.black.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .onChange(of: viewModel.transcript) {
                    withAnimation {
                        proxy.scrollTo("transcript", anchor: .bottom)
                    }
                }
            }
        }
    }
}
