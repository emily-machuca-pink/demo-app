//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// Displays standalone speech transcription.
struct SpeechView: View {
    // MARK: - StateObject Properties
    
    @StateObject private var viewModel: SpeechViewModel
    
    // MARK: - Body
    
    var body: some View {
        content
            .navigationTitle("Speech")
            .toolbarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) {
                ToolBar()
                    .padding()
            }
            .task {
                await viewModel.prepare()
            }
            .onDisappear {
                viewModel.stop()
            }
            .environmentObject(viewModel)
    }
    
    // MARK: - Content
    
    @ViewBuilder
    private var content: some View {
        TranscriptView()
    }
    
    // MARK: - Initializer
    
    init(viewModel: SpeechViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }
}

private struct ToolBar: View {
    @EnvironmentObject private var viewModel: SpeechViewModel
    
    var body: some View {
        HStack {
            Spacer()
            
            CircleButton {
                Image(systemName: viewModel.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 60, height: 60)
            } action: {
                Task {
                    if viewModel.isRecording {
                        viewModel.stop()
                    } else {
                        await viewModel.start()
                    }
                }
            }
            
            Spacer()
        }
    }
}

private struct TranscriptView: View {
    @EnvironmentObject private var viewModel: SpeechViewModel
    
    var body: some View {
        ScrollViewReader { transcript in
            ScrollView {
                Text(
                    viewModel.transcript.isEmpty
                    ? "Tap Start to begin transcribing."
                    : viewModel.transcript
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .id("transcript")
            }
            .onChange(of: viewModel.transcript) {
                withAnimation {
                    transcript.scrollTo("transcript", anchor: .bottom)
                }
            }
        }
    }
}
