//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

extension CameraViewModel {
    // MARK: - Actions

    /// Switches between the front and back cameras.
    ///
    /// Errors are surfaced through the screen state via `didReceiveError(_:)`.
    func switchCamera() async {
        do {
            try await videoDevice.switchCamera()
        } catch {
            didReceiveError(error.localizedDescription)
        }
    }
}
