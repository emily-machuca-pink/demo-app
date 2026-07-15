//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

@main
struct DEMOApp: App {
    // MARK: - Body
    private let speechServices = SpeechServices()
    var body: some Scene {
        WindowGroup {
            ContentView(
                viewModel: CameraViewModel(),
                speechViewModel: SpeechViewModel(speechServices: speechServices),
                videoTranscriptionViewModel: MediaTranscriptionViewModel(speechServices: speechServices),
                aiViewModel: AIViewModel(
                        speechServices: speechServices,
                        aiService: DefaultAIService()
                    )
            )
        }
    }
}
