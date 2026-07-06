//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

@main
struct DEMOApp: App {
    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            ContentView(
                viewModel: CameraViewModel(),
                speechViewModel: SpeechViewModel(),
                videoTranscriptionViewModel: VideoTranscriptionViewModel()
            )
        }
    }
}
