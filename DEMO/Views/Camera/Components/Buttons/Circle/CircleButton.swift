//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import SwiftUI

/// A circular chrome button for controls overlaid on the camera preview.
///
/// Renders the given content in white over a translucent black circle,
/// providing a consistent look for the camera's icon controls.
struct CircleButton<Content: View>: View {
    // MARK: - Properties

    /// The action to perform when the button is tapped.
    let action: () -> Void

    /// The content displayed inside the circle.
    @ViewBuilder let content: () -> Content

    // MARK: - Initializer

    /// Creates a new circle button.
    ///
    /// - Parameters:
    ///   - content: The content displayed inside the circle.
    ///   - action: The action to perform when the button is tapped.
    init(@ViewBuilder content: @escaping () -> Content, action: @escaping () -> Void) {
        self.action = action
        self.content = content
    }

    // MARK: - Body

    var body: some View {
        Button(action: action) {
            content()
                .foregroundStyle(.white)
                .background(.black.opacity(0.34))
                .clipShape(Circle())
        }
    }
}
