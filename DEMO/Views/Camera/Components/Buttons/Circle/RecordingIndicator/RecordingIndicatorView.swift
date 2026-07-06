//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// A capsule badge indicating that a video recording is in progress.
struct RecordingIndicatorView: View {
    // MARK: - Body

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(.red)
                .frame(width: 9, height: 9)

            Text("RECORDING")
                .font(.caption.weight(.bold))
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(.black.opacity(0.34))
        .clipShape(Capsule())
    }
}
