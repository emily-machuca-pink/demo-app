// ContentView.swift
import SwiftUI

struct ContentView: View {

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
            }
            .padding()
            .navigationTitle("DEMO")
            .fullScreenCover(isPresented: $isCameraPresented) {
                CameraView()
            }
        }
    }
}
