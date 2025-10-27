import SwiftUI
import AVFoundation

struct CameraView: UIViewRepresentable {
    let service: CameraService

    func makeUIView(context: Context) -> PreviewHost {
        let layer = service.makePreviewLayer()
        return PreviewHost(previewLayer: layer)
    }

    func updateUIView(_ uiView: PreviewHost, context: Context) { }

    final class PreviewHost: UIView {
        private let previewLayer: AVCaptureVideoPreviewLayer

        init(previewLayer: AVCaptureVideoPreviewLayer) {
            self.previewLayer = previewLayer
            super.init(frame: .zero)
            layer.addSublayer(previewLayer)
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            previewLayer.frame = bounds
            if let c = previewLayer.connection, c.isVideoOrientationSupported {
                c.videoOrientation = .portrait
            }
            previewLayer.videoGravity = .resizeAspectFill
        }
    }
}
