import Foundation
import FoundationModels

@available(iOS 26, *)
struct FoundationModels {

    private let session = LanguageModelSession()

    func answer(
        question: String,
        transcript: String
    ) async throws -> String {

        let prompt = """
        You are answering questions about a speech transcript.

        Transcript:
        \(transcript)

        Question:
        \(question)

        Answer using only the information contained in the transcript.
        If the transcript does not contain the answer, say that you don't know.
        Don't answer so simple, not just a single word, try to give a complete answer
        """

        return try await session.respond(to: prompt).content
    }
}
