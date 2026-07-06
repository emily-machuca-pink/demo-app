//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import CoreMedia

extension CMSampleBuffer {
    /// Converts the sample buffer's audio data into an `AVAudioPCMBuffer`.
    ///
    /// Builds an `AVAudioFormat` from the buffer's stream description and copies
    /// the PCM data into a new buffer, preserving the source format. Consumers
    /// can convert the result to their target format with an `AVAudioConverter`.
    ///
    /// - Returns: A PCM buffer with the sample data, or `nil` when the buffer
    ///            contains no audio or the format cannot be represented.
    nonisolated func makePCMBuffer() -> AVAudioPCMBuffer? {
        guard let formatDescription = CMSampleBufferGetFormatDescription(self),
              let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription),
              let format = AVAudioFormat(streamDescription: streamDescription)
        else { return nil }

        let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(self))

        guard frameCount > 0,
              let pcmBuffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
        else { return nil }

        pcmBuffer.frameLength = frameCount

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            self,
            at: 0,
            frameCount: Int32(frameCount),
            into: pcmBuffer.mutableAudioBufferList
        )

        guard status == noErr else { return nil }

        return pcmBuffer
    }
}
