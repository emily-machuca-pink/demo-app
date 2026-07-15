//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import Foundation

/// Shared speech infrastructure.
///
/// Owns the objects that multiple speech-related features consume,
/// allowing transcription producers and consumers to remain decoupled.
final class SpeechServices {

    let broadcaster = SpeechTranscriptBroadcaster()
}
