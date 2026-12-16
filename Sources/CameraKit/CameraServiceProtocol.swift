import AVFoundation
import UIKit
import Combine
import SwiftUI

/// Protocol defining the interface for a camera service
@MainActor
public protocol CameraServiceProtocol {
    /// The active capture session
    var captureSession: AVCaptureSession { get }
    
    /// Publisher for the most recently captured image
    var capturedImage: CurrentValueSubject<UIImage?, Never> { get }
    
    /// Publisher for the current device orientation
    var deviceOrientation: CurrentValueSubject<UIDeviceOrientation, Never> { get }
    
    /// Publisher for the session running state
    var isSessionRunning: CurrentValueSubject<Bool, Never> { get }
    
    /// Publisher for any errors that occur
    var error: CurrentValueSubject<Error?, Never> { get }
    
    /// Orientation manager for orientation tracking
    var orientationManager: OrientationManager { get }
    
    /// Checks camera permissions
    /// - Returns: Whether camera access is authorized
    func checkPermissions() async -> Bool
    
    /// Clears the captured image
    func clearCapturedImage()

    /// Gets the camera ready: asks permission and sets up the session. Throws `CameraError` if it can't.
    func prepareSession() async throws
    
    /// Starts the capture session
    func startSession() async
    
    /// Stops the capture session
    func stopSession() async
    
    /// Captures a photo
    /// - Throws: CameraError if capture fails
    func capturePhoto() async throws

    /// Captures a photo and returns its file data (HEIC or JPEG), with an orientation tag that turns it upright.
    /// Unlike `capturePhoto()`, it doesn't publish on `capturedImage`.
    func capturePhotoData() async throws -> Data
    
    /// Returns the current device orientation
    /// - Returns: The current device orientation
    func getCurrentOrientation() -> UIDeviceOrientation

    /// Focuses the camera at the given point in the preview layer's coordinate space
    func focus(at point: CGPoint, in previewLayer: AVCaptureVideoPreviewLayer)
}
