//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI
internal import UniformTypeIdentifiers

struct MediaTranscriptionView: View {
    // MARK: - StateObject Properties

    @StateObject private var viewModel: MediaTranscriptionViewModel

    // MARK: - State Properties

    @State private var isImporterPresented = false

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Button {
                    isImporterPresented = true
                } label: {
                    Label("Choose Audio or Video", systemImage: "folder.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.state == .loading || viewModel.state == .transcribing)

                content

                Spacer()
            }
            .padding()
            .navigationTitle("Media Transcription")
            .toolbarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $isImporterPresented,
                allowedContentTypes: [.movie, .audio],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }

                    Task {
                        await viewModel.transcribe(url: url)
                    }

                case .failure(let error):
                    print(error)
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
            Text("Pick an audio or video file to transcribe.")
                .foregroundStyle(.secondary)

        case .loading:
            ProgressView("Importing file…")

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
        if viewModel.state == .transcribing,
           viewModel.transcript.isEmpty {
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

    init(viewModel: MediaTranscriptionViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }
}
