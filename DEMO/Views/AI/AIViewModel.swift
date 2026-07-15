import Foundation
import Combine

@MainActor
final class AIViewModel: ObservableObject {

    @Published private(set) var answer = ""

    private let speechServices: SpeechServices
    private let aiService: AIService

    private var transcript = ""
    private var transcriptTask: Task<Void, Never>?

    init(
        speechServices: SpeechServices,
        aiService: AIService
    ) {

        self.speechServices = speechServices
        self.aiService = aiService

        transcriptTask = Task {

            let stream = await speechServices.broadcaster.subscribe()

            for await result in stream {
                self.transcript = result.text
            }
        }
    }

    func ask(_ question: String) async {

        do {

            answer = try await aiService.ask(
                question: question,
                transcript: transcript
            )

        } catch {

            print(error)
        }
    }

    deinit {
        transcriptTask?.cancel()
    }
}
