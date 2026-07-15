//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Combine
import Foundation

@MainActor
final class SpeechViewModel: ObservableObject {
    // MARK: - Private Properties

    private let session: SpeechSession
    private var transcriptTask: Task<Void, Never>?
    private let speechServices: SpeechServices

    // MARK: - Published Properties

    /// Indicates whether the microphone is being captured and transcribed.
    @Published private(set) var isRecording = false

    /// The accumulated transcription text.
    @Published private(set) var transcript = ""
    
    @Published private(set) var segments: [SpeechTranscriptSegment] = []

    // MARK: - Initializer

    /// Creates a new speech view model.
    ///
    /// Marked `nonisolated` so it can be called from nonisolated contexts,
    /// such as a SwiftUI view's initializer; it only assigns stored properties.
    ///
    /// - Parameter session: The speech session. Defaults to a standalone
    ///   session backed by the device microphone (`AudioDevice`).
    nonisolated init(speechServices: SpeechServices, session: SpeechSession? = nil) {
        self.speechServices = speechServices
        if let session {
            self.session = session
        } else {
            self.session = SpeechSession(broadcaster: speechServices.broadcaster)
        }
    }

    // MARK: - Instance methods

    /// Preloads the speech assets so `start()` is fast.
    ///
    /// Call it when the consuming screen appears; it is safe to call repeatedly.
    func prepare() async {
        await session.prepare()
    }

    /// Starts capturing and transcribing the microphone.
    ///
    /// Transcript snapshots are assigned into the published `transcript`. When the
    /// stream finishes on its own (for example, after an analysis error),
    /// `isRecording` returns to `false` automatically.
    func start() async {
        guard !isRecording else { return }

        do {
            let transcripts = await speechServices.broadcaster.subscribe()
            try await session.start()

            isRecording = true
            transcript = ""
            segments = []

            transcriptTask = Task { [weak self] in
                for await result in transcripts {
                    guard let self, !Task.isCancelled else { return }
                    self.transcript = result.text
                    self.segments = result.segments
                }

                self?.isRecording = false
            }
        } catch {
            print("SpeechViewModel: unable to start:", error)
        }
    }

    /// Stops capturing and finalizes the transcription.
    ///
    /// The transcript task is intentionally NOT cancelled: stopping finalizes
    /// the analysis, which delivers the last results moments later — the task
    /// drains them into `transcript` and completes when the stream finishes.
    /// The next processor is preloaded so a following `start()` is immediate.
    func stop() {
        session.stop()

        isRecording = false
        transcriptTask = nil

        Task {
            await session.prepare()
        }
    }
}
