import AVFoundation
import SwiftUI
import ASimpleCameraKit

/// The live picture from a `CameraService`, turned to match the interface. A tap focuses there.
public struct CameraPreview: UIViewRepresentable {
    let camera: CameraService

    public init(camera: CameraService) {
        self.camera = camera
    }

    public func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = camera.captureSession
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onTap = { [camera] point, layer in camera.focus(at: point, in: layer) }
        return view
    }

    public func updateUIView(_ uiView: PreviewView, context: Context) {}

    public final class PreviewView: UIView {
        override public class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        // The layer class above makes this cast always succeed.
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onTap: ((CGPoint, AVCaptureVideoPreviewLayer) -> Void)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not used")
        }

        @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
            onTap?(recognizer.location(in: self), previewLayer)
        }

        override public func layoutSubviews() {
            super.layoutSubviews()
            turnToInterface()
        }

        /// The sensor is landscape; the picture turns with the interface, not with the device.
        private func turnToInterface() {
            guard let connection = previewLayer.connection,
                  let orientation = window?.windowScene?.interfaceOrientation else { return }
            if #available(iOS 17.0, *) {
                let angle: CGFloat = switch orientation {
                case .landscapeRight: 0
                case .landscapeLeft: 180
                case .portraitUpsideDown: 270
                default: 90
                }
                if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
            } else if connection.isVideoOrientationSupported,
                      let videoOrientation = AVCaptureVideoOrientation(rawValue: orientation.rawValue) {
                // UIInterfaceOrientation and AVCaptureVideoOrientation share their raw values.
                connection.videoOrientation = videoOrientation
            }
        }
    }
}
