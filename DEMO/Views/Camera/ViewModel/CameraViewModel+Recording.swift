//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

extension CameraViewModel {
    // MARK: - Recording

    /// Toggles the video recording state between start and stop.
    ///
    /// This function manages the recording lifecycle by checking the current
    /// recording flag and performing the appropriate action. Starting a
    /// recording also starts the live transcription pipeline; stopping it
    /// ends transcription and publishes the resulting file URL.
    func toggleVideoRecording() async {
        if isRecordingVideo {
            await stopVideoRecording()
        } else {
            await startVideoRecording()
        }
    }

    // MARK: - Private methods

    private func startVideoRecording() async {
        guard !isRecordingVideo else { return }
        
        isRecordingVideo = true
        await startSpeech()

        do {
            try await videoDevice.startRecording()
        } catch {
            isRecordingVideo = false
            endSpeech()
            didReceiveError(error.localizedDescription)
        }
    }

    private func stopVideoRecording() async {
        guard isRecordingVideo else { return }

        isRecordingVideo = false
        endSpeech()

        do {
            let url = try await videoDevice.stopRecording()
            
            capturedMedia = Media(url: url)
        } catch {
            didReceiveError(error.localizedDescription)
        }
        Task {
            await speechSession.prepare()
        }
    }
}
