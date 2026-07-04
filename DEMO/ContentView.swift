import Speech
import SwiftUI
import AVFoundation

struct ContentView: View {

    @State private var manager: SpeechManager?
    @State private var isRecording = false
    @State private var isCameraPresented = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Button {
                    isCameraPresented = true
                } label: {
                    Label("Open Camera", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(isRecording ? "Stop Speech" : "Start Speech") {

                    Task {
                        do {
                            if isRecording {
                                manager?.stopRecording()
                                manager = nil
                                isRecording = false
                                return
                            }

                            try await requestPermissions()

                            manager = try await SpeechManager.create()

                            manager?.observeTranscription()
                            manager?.startAnalysis()
                            try manager?.startRecording()

                            isRecording = true

                        } catch {
                            print("Error:", error)
                        }
                    }
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("DEMO")
            .fullScreenCover(isPresented: $isCameraPresented) {
                CameraView()
            }
        }
    }

    // MARK: - PERMISSIONS
    func requestPermissions() async throws {

        let speechStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }

        guard speechStatus == .authorized else {
            throw NSError(domain: "Speech", code: 1)
        }

        if #available(iOS 17.0, *) {

            let granted = await AVAudioApplication.requestRecordPermission()

            guard granted else {
                throw NSError(domain: "Microphone", code: 2)
            }

        } else {

            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)

            let granted = await withCheckedContinuation { cont in
                session.requestRecordPermission { ok in
                    cont.resume(returning: ok)
                }
            }

            guard granted else {
                throw NSError(domain: "Microphone", code: 2)
            }
        }
    }
}
