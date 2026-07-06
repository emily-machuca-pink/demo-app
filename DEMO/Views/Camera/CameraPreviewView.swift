//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import AVFoundation
import SwiftUI

/// A SwiftUI wrapper around `AVCaptureVideoPreviewLayer` for displaying the camera feed.
struct CameraPreviewView: UIViewRepresentable {
    // MARK: - Properties

    /// The capture session whose output is rendered in the preview.
    let session: AVCaptureSession

    // MARK: - UIViewRepresentable

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.videoPreviewLayer.session = session
    }
}

/// A `UIView` whose backing layer is an `AVCaptureVideoPreviewLayer`.
final class PreviewView: UIView {
    // MARK: - Computed Properties

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    /// The backing layer, typed as a video preview layer.
    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}
