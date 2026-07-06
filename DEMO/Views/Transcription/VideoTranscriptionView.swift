//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import PhotosUI
import SwiftUI

/// Lets the user pick a video from the photo library and transcribes its audio.
struct VideoTranscriptionView: View {
    // MARK: - StateObject Properties

    @StateObject private var viewModel: VideoTranscriptionViewModel

    // MARK: - State Properties

    @State private var selectedVideo: PhotosPickerItem?

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                PhotosPicker(selection: $selectedVideo, matching: .videos) {
                    Label("Choose Video", systemImage: "video.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.state == .loading || viewModel.state == .transcribing)

                content

                Spacer()
            }
            .padding()
            .navigationTitle("Video Transcription")
            .toolbarTitleDisplayMode(.inline)
            .onChange(of: selectedVideo) {
                guard let selectedVideo else { return }

                Task {
                    await viewModel.transcribe(item: selectedVideo)
                }
            }
            .onDisappear {
                viewModel.cancel()
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle:
            Text("Pick a video to transcribe its audio.")
                .foregroundStyle(.secondary)

        case .loading:
            ProgressView("Importing video…")

        case .transcribing, .finished:
            transcriptSection

        case .failed(let message):
            Text(message)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var transcriptSection: some View {
        if viewModel.state == .transcribing, viewModel.transcript.isEmpty {
            ProgressView("Transcribing…")
        }

        if !viewModel.transcript.isEmpty {
            ScrollViewReader { proxy in
                ScrollView {
                    Text(viewModel.transcript)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id("transcript")
                }
                .onChange(of: viewModel.transcript) {
                    withAnimation {
                        proxy.scrollTo("transcript", anchor: .bottom)
                    }
                }
            }
        }

        if viewModel.state == .finished {
            Label("Transcription finished", systemImage: "checkmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(.green)
        }
    }

    // MARK: - Initializer

    /// Creates a new video transcription view.
    ///
    /// - Parameter viewModel: The view model driving the screen.
    init(viewModel: VideoTranscriptionViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }
}
