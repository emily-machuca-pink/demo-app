//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

extension CameraViewModel {
    // MARK: - Speech

    /// Ends the live transcription for the current recording.
    ///
    /// Stops the speech session. The transcript task is intentionally NOT
    /// cancelled: stopping finalizes the analysis, which delivers the last
    /// results moments later — the task drains them into `transcript` and
    /// completes on its own when the stream finishes.
    func endSpeech() {
        speechSession.stop()

        transcriptTask = nil
    }

    /// Starts live transcription for the current recording.
    ///
    /// Starts the speech session and assigns transcript snapshots
    /// into the published `transcript`.
    ///
    /// Transcription is best-effort: if access is denied or the pipeline
    /// fails, the video recording continues without a transcript.
    func startSpeech() async {
        do {
            let transcripts = await speechServices.broadcaster.subscribe()

            try await speechSession.start()
            
            transcript = ""
            segments = []
            transcriptTask = Task { [weak self] in
                for await result in transcripts {
                    guard let self, !Task.isCancelled else { return }
                    self.transcript = result.text
                    self.segments = result.segments
                }
            }
        } catch {
            print("Speech unavailable:", error)
        }
    }
}
