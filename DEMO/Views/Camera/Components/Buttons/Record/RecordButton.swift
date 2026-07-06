//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// A customizable record button view that toggles between recording and stopped states.
///
/// This view displays a circular button whose inner shape transforms into a
/// rounded rectangle when recording, and provides smooth animations for
/// state transitions. It reads the shared `CameraViewModel` from the
/// environment and drives the recording lifecycle directly.
struct RecordButton: View {
    // MARK: - EnvironmentObject Properties

    @EnvironmentObject var viewModel: CameraViewModel

    // MARK: - Body

    var body: some View {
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
        .disabled(viewModel.state != .initialized)
        .accessibilityLabel(viewModel.isRecordingVideo ? "Stop recording" : "Start recording")
    }
}
