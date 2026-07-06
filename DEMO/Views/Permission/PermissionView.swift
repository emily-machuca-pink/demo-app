//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// A full-screen placeholder shown when the camera cannot be used.
///
/// Displayed when permissions are denied or when the capture session
/// fails to configure or start.
struct PermissionView: View {
    // MARK: - Properties

    /// The supporting message explaining the reason or the fix.
    let message: String

    /// The short headline describing the problem.
    let title: String

    // MARK: - Body

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "camera.fill")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(.white)

            Text(title)
                .font(.headline)
                .foregroundStyle(.white)

            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.72))
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}
