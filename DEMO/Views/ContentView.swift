//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// The landing screen of the demo.
///
/// Provides the entry points to the camera flow (with live transcription
/// while recording), standalone speech transcription, and transcription
/// of uploaded videos.
struct ContentView: View {
    // MARK: - Private properties

    private let viewModel: CameraViewModel
    private let speechViewModel: SpeechViewModel
    private let videoTranscriptionViewModel: MediaTranscriptionViewModel
    private let aiViewModel: AIViewModel
    // MARK: - State Properties

    @State private var isCameraPresented = false
    @State private var isSpeechPresented = false
    @State private var isVideoTranscriptionPresented = false
    @State private var isAIPresented = false

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Button {
                    isCameraPresented = true
                } label: {
                    Label("Open Camera", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    isSpeechPresented = true
                } label: {
                    Label("Start Speech", systemImage: "waveform")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    isVideoTranscriptionPresented = true
                } label: {
                    Label("Transcribe From Audio or Video File", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button {
                    isAIPresented = true
                } label: {
                    Label("Foundation Models", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("Speech Demo App")
            .fullScreenCover(isPresented: $isCameraPresented) {
                CameraView(viewModel: viewModel)
            }
            .sheet(isPresented: $isSpeechPresented) {
                SpeechView(viewModel: speechViewModel)
            }
            .sheet(isPresented: $isVideoTranscriptionPresented) {
                MediaTranscriptionView(viewModel: videoTranscriptionViewModel)
            }
            .sheet(isPresented: $isAIPresented) {
                AIView(viewModel: aiViewModel)
            }
        }
    }

    // MARK: - Initializer

    init(
        viewModel: CameraViewModel,
        speechViewModel: SpeechViewModel,
        videoTranscriptionViewModel: MediaTranscriptionViewModel,
        aiViewModel: AIViewModel
    ) {
        self.viewModel = viewModel
        self.speechViewModel = speechViewModel
        self.videoTranscriptionViewModel = videoTranscriptionViewModel
        self.aiViewModel = aiViewModel
    }
}
