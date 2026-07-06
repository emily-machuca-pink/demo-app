//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation

/// Computes the RMS energy of PCM buffers, used for voice-activity detection.
///
/// The detector supports float, 16-bit, and 32-bit integer channel data and
/// normalizes integer samples so the same threshold can be applied regardless
/// of the underlying sample format.
struct AudioEnergyDetector {
    // MARK: - Instance methods

    /// Computes the root-mean-square energy of the first channel of a buffer.
    ///
    /// - Parameter buffer: The PCM buffer to analyze.
    /// - Returns: The normalized RMS energy, or `0` when the format is unsupported.
    func rmsEnergy(for buffer: AVAudioPCMBuffer) -> Float {
        if let floatChannelData = buffer.floatChannelData {
            return rmsEnergy(
                samples: floatChannelData[0],
                frameLength: Int(buffer.frameLength)
            )
        }

        if let int16ChannelData = buffer.int16ChannelData {
            return rmsEnergy(
                samples: int16ChannelData[0],
                frameLength: Int(buffer.frameLength)
            )
        }

        if let int32ChannelData = buffer.int32ChannelData {
            return rmsEnergy(
                samples: int32ChannelData[0],
                frameLength: Int(buffer.frameLength)
            )
        }

        return 0
    }

    // MARK: - Private methods

    private func rmsEnergy(samples: UnsafePointer<Float>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }

        var sumOfSquares: Float = 0
        for index in 0..<frameLength {
            let sample = samples[index]
            sumOfSquares += sample * sample
        }

        return sqrt(sumOfSquares / Float(frameLength))
    }

    private func rmsEnergy(samples: UnsafePointer<Int16>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }

        var sumOfSquares: Float = 0
        for index in 0..<frameLength {
            let sample = Float(samples[index]) / Float(Int16.max)
            sumOfSquares += sample * sample
        }

        return sqrt(sumOfSquares / Float(frameLength))
    }

    private func rmsEnergy(samples: UnsafePointer<Int32>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }

        var sumOfSquares: Float = 0
        for index in 0..<frameLength {
            let sample = Float(samples[index]) / Float(Int32.max)
            sumOfSquares += sample * sample
        }

        return sqrt(sumOfSquares / Float(frameLength))
    }
}
