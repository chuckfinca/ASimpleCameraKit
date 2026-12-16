import SwiftUI
import ASimpleCameraKit

/// `CaptureCameraViewController` in SwiftUI. In an app that rotates, the screen stays in portrait only if the app
/// delegate returns `InterfaceOrientationLock.supportedOrientations`.
///
/// ```swift
/// CaptureCameraView(cameraService: camera, style: style,
///                   accessories: [.bottomTrailing: AnyView(doneButton)],
///                   onCapture: { photo in pages.append(photo.data) },
///                   onCancel: close)
/// ```
public struct CaptureCameraView: UIViewControllerRepresentable {
    let cameraService: CameraServiceProtocol
    let style: CaptureCameraStyle
    /// Slots left out are empty. Each is hosted on its own and doesn't see this view's environment.
    let accessories: [CaptureCameraAccessorySlot: AnyView]
    let onCapture: (CapturedPhoto) -> Void
    let onCancel: () -> Void
    let onFailToStart: (Error) -> Void
    let onFailToCapture: (Error) -> Void

    public init(cameraService: CameraServiceProtocol,
                style: CaptureCameraStyle = CaptureCameraStyle(),
                accessories: [CaptureCameraAccessorySlot: AnyView] = [:],
                onCapture: @escaping (CapturedPhoto) -> Void,
                onCancel: @escaping () -> Void,
                onFailToStart: @escaping (Error) -> Void = { _ in },
                onFailToCapture: @escaping (Error) -> Void = { _ in }) {
        self.cameraService = cameraService
        self.style = style
        self.accessories = accessories
        self.onCapture = onCapture
        self.onCancel = onCancel
        self.onFailToStart = onFailToStart
        self.onFailToCapture = onFailToCapture
    }

    public func makeUIViewController(context: Context) -> CaptureCameraViewController {
        let controller = CaptureCameraViewController(cameraService: cameraService, style: style)
        controller.delegate = context.coordinator
        return controller
    }

    public func updateUIViewController(_ controller: CaptureCameraViewController, context: Context) {
        context.coordinator.parent = self
        controller.style = style
        for slot in CaptureCameraAccessorySlot.allCases {
            if let accessory = accessories[slot] {
                controller.setAccessory(accessory, in: slot)
            } else {
                controller.removeAccessory(in: slot)
            }
        }
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    public final class Coordinator: CaptureCameraViewControllerDelegate {
        var parent: CaptureCameraView

        init(parent: CaptureCameraView) {
            self.parent = parent
        }

        public func captureCameraDidCancel(_ controller: CaptureCameraViewController) {
            parent.onCancel()
        }

        public func captureCamera(_ controller: CaptureCameraViewController, didCapture photo: CapturedPhoto) {
            parent.onCapture(photo)
        }

        public func captureCamera(_ controller: CaptureCameraViewController, didFailToStartWith error: Error) {
            parent.onFailToStart(error)
        }

        public func captureCamera(_ controller: CaptureCameraViewController, didFailToCaptureWith error: Error) {
            parent.onFailToCapture(error)
        }
    }
}
