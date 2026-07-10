import Foundation

protocol SpeechOutputProcessing: AudioOutputProcessor {

    func startProcessing()

    func transcripts() -> AsyncStream<SpeechTranscriptResult>

}
