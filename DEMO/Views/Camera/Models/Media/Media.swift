//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import UIKit

/// Represents media captured during a camera session.
///
/// A media instance can contain either a photo or a recorded video and is used
/// to drive the gallery presentation after capture.
struct Media: Identifiable {
    /// A unique identity for SwiftUI presentation.
    let id = UUID()

    let url: URL
}
