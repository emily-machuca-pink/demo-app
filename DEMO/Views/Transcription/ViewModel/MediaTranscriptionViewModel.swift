//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Combine
import Foundation
import SwiftUI

@MainActor
final class MediaTranscriptionViewModel: ObservableObject {
    
    enum State: Equatable {
        case failed(String)
        case finished
        case idle
        case loading
        case transcribing
    }

    // MARK: - Private Properties

    private var session: SpeechSession?
    private let speechServices: SpeechServices

    // MARK: - Published Properties

    @Published private(set) var state = State.idle

    @Published private(set) var transcript = ""

    @Published private(set) var segments: [SpeechTranscriptSegment] = []

    // MARK: - Initializer

    nonisolated init(speechServices: SpeechServices) {
        self.speechServices = speechServices
    }

    // MARK: - Instance methods

    func cancel() {
        session?.stop()
    }

    /// Transcribes the audio track of the media file at the given URL.
    func transcribe(url: URL) async {
        state = .loading
        
        transcript = ""
        segments = []
        
        do {
            let localURL = try makeLocalCopy(of: url)
            
            defer {
                try? FileManager.default.removeItem(at: localURL)
            }
            
            let session = SpeechSession(source: MediaFileAudioSource(url: localURL), broadcaster: speechServices.broadcaster)
            self.session = session

            let transcripts = await speechServices.broadcaster.subscribe()
            
            try await session.start()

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

    // MARK: - Private methods

    /// Creates a temporary local copy of a security-scoped file.
    ///
    /// Files returned by `fileImporter` may reside in iCloud Drive or another
    /// external provider. Copying them into the app's temporary directory
    /// ensures they remain readable for the duration of the transcription.
    ///
    /// - Parameter url: The imported file URL.
    /// - Returns: A local URL inside the app's temporary directory.
    /// - Throws: An error if the file cannot be accessed or copied.
    private func makeLocalCopy(of url: URL) throws -> URL {
        guard url.startAccessingSecurityScopedResource() else {
            throw MediaFileAudioSourceError.cannotReadAudio
        }

        defer {
            url.stopAccessingSecurityScopedResource()
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(url.pathExtension)

        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }

        try FileManager.default.copyItem(at: url, to: destination)

        return destination
    }
}
