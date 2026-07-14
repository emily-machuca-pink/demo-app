

import Foundation

actor SpeechRecognitionStateActor {
    
    var previousChunksText: String = ""
    var previousChunksSegments: [SpeechTranscriptSegment] = []
    var previousChunksDuration: TimeInterval = 0
    var currentChunkDuration: TimeInterval = 0
    
    var chunkContinuation: CheckedContinuation<Void, Error>?
    
    func getStateValues() -> (text: String, segments: [SpeechTranscriptSegment], duration: TimeInterval) {
        return (previousChunksText, previousChunksSegments, previousChunksDuration)
    }
    
    func getCurrentChunkDuration() -> TimeInterval {
        return currentChunkDuration
    }
    
    func incrementCurrentChunkDuration(by duration: TimeInterval) {
        currentChunkDuration += duration
    }
    
    func savePreviousChunk(text: String, segments: [SpeechTranscriptSegment]) {
        previousChunksText = text
        previousChunksSegments = segments
        previousChunksDuration += currentChunkDuration
        currentChunkDuration = 0
    }
    
    func resetCurrentChunkDuration() {
        previousChunksDuration += currentChunkDuration
        currentChunkDuration = 0
    }
    
    func setChunkContinuation(_ continuation: CheckedContinuation<Void, Error>?) {
        self.chunkContinuation = continuation
    }
    
    func getAndClearChunkContinuation() -> CheckedContinuation<Void, Error>? {
        let cont = chunkContinuation
        chunkContinuation = nil
        return cont
    }
    
    func getFinalState() -> (text: String, segments: [SpeechTranscriptSegment]) {
        return (previousChunksText, previousChunksSegments)
    }
}
