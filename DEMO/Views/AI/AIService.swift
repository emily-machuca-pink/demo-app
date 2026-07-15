import Foundation

protocol AIService {
    func ask(
        question: String,
        transcript: String
    ) async throws -> String
}

@available(iOS 26, *)
final class DefaultAIService: AIService {

    private let foundationModels = FoundationModels()

    func ask(
        question: String,
        transcript: String
    ) async throws -> String {

        try await foundationModels.answer(
            question: question,
            transcript: transcript
        )
    }
}
