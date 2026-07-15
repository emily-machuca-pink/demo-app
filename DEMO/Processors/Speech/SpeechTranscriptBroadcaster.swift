//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// Broadcasts transcript updates to multiple subscribers.
///
/// Each subscriber receives every transcript emitted after subscribing.
/// The broadcaster does not own the transcription process; it only
/// distributes `SpeechTranscriptResult` values.
actor SpeechTranscriptBroadcaster {

    // MARK: - Private Properties

    private var continuations: [UUID: AsyncStream<SpeechTranscriptResult>.Continuation] = [:]

    // MARK: - Public Methods

    func subscribe() -> AsyncStream<SpeechTranscriptResult> {
        let (stream, continuation) = AsyncStream.makeStream(of: SpeechTranscriptResult.self)
        let id = UUID()

        continuations[id] = continuation

        continuation.onTermination = { [weak self] _ in
            Task {
                await self?.removeContinuation(id)
            }
        }
        
        return stream
    }
    func publish(_ transcript: SpeechTranscriptResult) {
        for continuation in continuations.values {
            continuation.yield(transcript)
        }
    }

    func finish() {
        for continuation in continuations.values {
            continuation.finish()
        }

        continuations.removeAll()
    }

    // MARK: - Private Methods

    private func removeContinuation(_ id: UUID) {
        continuations.removeValue(forKey: id)
    }
}
