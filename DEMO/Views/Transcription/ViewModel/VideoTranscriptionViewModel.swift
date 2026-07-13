//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Combine
import Foundation
import PhotosUI
import SwiftUI

@MainActor
final class VideoTranscriptionViewModel: ObservableObject {
    /// Represents the user-facing state of the video transcription flow.
    enum State: Equatable {
        /// The flow failed with a user-displayable message.
        case failed(String)

        /// The transcription completed.
        case finished

        /// Nothing is running; ready to pick a video.
        case idle

        /// The selected video is being imported.
        case loading

        /// The video's audio is being transcribed.
        case transcribing
    }

    // MARK: - Private Properties

    private var session: SpeechSession?

    // MARK: - Published Properties

    /// The current user-facing state of the flow.
    @Published private(set) var state = State.idle

    /// The accumulated transcription text.
    @Published private(set) var transcript = ""

    /// Time-aligned segments backing `transcript`, in chronological order.
    ///
    /// Engine-independent: available the same way whether the active
    /// `SpeechSession` is using `SpeechAnalyzer` or `SFSpeechRecognizer`.
    /// This is what a captions/SRT exporter or a checklist matcher should
    /// read from instead of re-deriving timing from `transcript`.
    @Published private(set) var segments: [SpeechTranscriptSegment] = []

    // MARK: - Initializer

    /// Creates a new video transcription view model.
    ///
    /// Marked `nonisolated` so it can be called from nonisolated contexts,
    /// such as the app declaration; it has no stored dependencies.
    nonisolated init() {}

    // MARK: - Instance methods

    /// Cancels an in-flight transcription, if any.
    func cancel() {
        session?.stop()
    }

    /// Imports the selected photo-library item and transcribes its audio.
    ///
    /// - Parameter item: The video picked from the photo library.
    func transcribe(item: PhotosPickerItem) async {
        state = .loading

        do {
            guard let movie = try await item.loadTransferable(type: MovieFile.self) else {
                throw MediaFileAudioSourceError.cannotReadAudio
            }

            await transcribe(url: movie.url)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Transcribes the audio track of the media file at the given URL.
    ///
    /// Creates a `SpeechSession` backed by a `MediaFileAudioSource`, consumes
    /// its transcript stream until the file has been fully processed, and
    /// publishes the accumulated text.
    ///
    /// - Parameter url: The URL of the video or audio file to transcribe.
    func transcribe(url: URL) async {
        let session = SpeechSession(source: MediaFileAudioSource(url: url))
        self.session = session

        transcript = ""
        segments = []

        do {
            let transcripts = try await session.start()

            state = .transcribing

            for await result in transcripts {
                transcript = result.text
                segments = result.segments
            }

            session.stop()

            state = .finished
        } catch {
            state = .failed(error.localizedDescription)
        }

        self.session = nil
    }
}
