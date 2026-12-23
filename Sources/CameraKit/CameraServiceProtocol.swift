import AVFoundation
import UIKit
import Combine
import SwiftUI

/// What the camera screens need from a camera: `CameraService`, or a stand-in for tests and previews.
@MainActor
public protocol CameraServiceProtocol {
    var captureSession: AVCaptureSession { get }
    var capturedImage: CurrentValueSubject<UIImage?, Never> { get }
    var deviceOrientation: CurrentValueSubject<UIDeviceOrientation, Never> { get }
    var isSessionRunning: CurrentValueSubject<Bool, Never> { get }
    var error: CurrentValueSubject<Error?, Never> { get }
    var orientationManager: OrientationManager { get }

    func checkPermissions() async -> Bool
    /// Asks permission and sets up the session. Throws `CameraError` if it can't.
    func prepareSession() async throws
    func startSession() async
    func stopSession() async

    /// Publishes the photo on `capturedImage`.
    func capturePhoto() async throws
    /// Returns the photo's file data (HEIC or JPEG), with an orientation tag that turns it upright, and doesn't
    /// publish it.
    func capturePhotoData() async throws -> Data
    func clearCapturedImage()

    func getCurrentOrientation() -> UIDeviceOrientation
    /// `point` is in the preview layer's coordinates.
    func focus(at point: CGPoint, in previewLayer: AVCaptureVideoPreviewLayer)
}
