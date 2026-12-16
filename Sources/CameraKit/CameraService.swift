import AVFoundation
import UIKit
import Combine
import SwiftUI

/// How large a photo the camera is asked for.
public enum PhotoResolution: Sendable {
    /// What AVFoundation gives by default (12 MP on recent iPhones).
    case standard
    /// The largest size the camera's active format supports (up to 48 MP on recent iPhones).
    case maximum
}

/// A service that manages camera functionality
@MainActor
public final class CameraService: NSObject, CameraServiceProtocol, ObservableObject {
    // MARK: - Published Properties

    /// For a preview layer only. Configuration, start and stop happen on a background queue (`SessionQueue`).
    public var captureSession: AVCaptureSession { sessionQueue.session }
    public let capturedImage = CurrentValueSubject<UIImage?, Never>(nil)
    public let deviceOrientation = CurrentValueSubject<UIDeviceOrientation, Never>(.portrait)
    public let isSessionRunning = CurrentValueSubject<Bool, Never>(false)
    public let error = CurrentValueSubject<Error?, Never>(nil)

    // MARK: - Orientation Management

    /// Orientation manager for tracking device orientation
    public let orientationManager: OrientationManager

    // MARK: - Private Properties

    private let sessionQueue: SessionQueue
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization

    public init(photoResolution: PhotoResolution = .standard) {
        self.orientationManager = OrientationManager()
        self.sessionQueue = SessionQueue(photoResolution: photoResolution)
        super.init()
        setupOrientationSubscription()
    }

    private func setupOrientationSubscription() {
        // Forward orientation updates from manager to the deviceOrientation subject
        orientationManager.$currentOrientation
            .sink { [weak self] newOrientation in
                self?.deviceOrientation.send(newOrientation)
            }
            .store(in: &cancellables)
    }

    /// Whether this device has the back camera the service uses. False on the simulator. Doesn't ask permission.
    public nonisolated static var hasBackCamera: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    // MARK: - Camera Permissions

    public func checkPermissions() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            error.send(CameraError.accessDenied)
            return false
        @unknown default:
            error.send(CameraError.unknownError)
            return false
        }
    }

    // MARK: - Session Setup

    /// A unified public method to prepare the camera.
    /// This is the recommended way to get the camera ready.
    public func prepareSession() async throws {
        guard await checkPermissions() else {
            throw CameraError.accessDenied
        }
        try await sessionQueue.configure()
    }

    // MARK: - Session Control

    public func startSession() async {
        await sessionQueue.start()
        isSessionRunning.send(true)
    }

    public func stopSession() async {
        await sessionQueue.stop()
        isSessionRunning.send(false)
    }

    // MARK: - Photo Capture

    /// Captures a photo and publishes it on `capturedImage`.
    public func capturePhoto() async throws {
        let data = try await capturePhotoData()
        guard let image = UIImage(data: data) else { throw CameraError.photoCaptureFailed }
        capturedImage.send(image)
    }

    /// Captures a photo and returns its file data (HEIC or JPEG).
    ///
    /// The pixels are as the sensor reads them; the file's orientation tag says how to turn them upright,
    /// taken from `orientationManager.captureOrientation` at the moment of capture.
    public func capturePhotoData() async throws -> Data {
        let orientation = orientationManager.captureOrientation
        deviceOrientation.send(orientation)
        return try await sessionQueue.capture(orientation: orientation)
    }

    public func focus(at point: CGPoint, in previewLayer: AVCaptureVideoPreviewLayer) {
        let devicePoint = previewLayer.captureDevicePointConverted(fromLayerPoint: point)
        sessionQueue.focus(at: devicePoint)
    }

    public func clearCapturedImage() {
        capturedImage.send(nil)
    }

    /// Returns the current device orientation
    /// - Returns: The current device orientation
    public func getCurrentOrientation() -> UIDeviceOrientation {
        return orientationManager.captureOrientation
    }
}

// MARK: - Session queue

/// Owns the `AVCaptureSession` and its photo output, and touches them only on its own serial queue, as Apple's
/// AVCam sample does: starting a session blocks for a noticeable time, so it must stay off the main thread.
///
/// `@unchecked Sendable` because AVFoundation's session classes aren't marked `Sendable`; every use of `session`,
/// `photoOutput` and the device below goes through `queue`. The exception is `session` handed out for
/// `AVCaptureVideoPreviewLayer`, which only reads it.
private final class SessionQueue: @unchecked Sendable {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let photoResolution: PhotoResolution
    private let queue = DispatchQueue(label: "ASimpleCameraKit.session")
    /// AVFoundation doesn't keep a capture's delegate alive, so it is kept here until the photo arrives.
    private var capturesInFlight: [Int64: PhotoCaptureDelegate] = [:]

    init(photoResolution: PhotoResolution) {
        self.photoResolution = photoResolution
    }

    func configure() async throws {
        try await run { try self.configureOnQueue() }
    }

    func start() async {
        await run { if !self.session.isRunning { self.session.startRunning() } }
    }

    func stop() async {
        await run { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// The photo's file data, with an orientation tag for `orientation`.
    func capture(orientation: UIDeviceOrientation) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                let settings = self.photoSettings()
                self.rotateConnection(to: orientation)
                let uniqueID = settings.uniqueID
                let delegate = PhotoCaptureDelegate(continuation: continuation) {
                    self.queue.async { self.capturesInFlight[uniqueID] = nil }
                }
                self.capturesInFlight[uniqueID] = delegate
                self.photoOutput.capturePhoto(with: settings, delegate: delegate)
            }
        }
    }

    func focus(at devicePoint: CGPoint) {
        queue.async {
            guard let device = (self.session.inputs.first as? AVCaptureDeviceInput)?.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch {
                print("CameraService: Could not lock device for focus configuration: \(error)")
            }
        }
    }

    // MARK: On the queue

    private func configureOnQueue() throws {
        // Configured once; a second prepare is a no-op.
        guard session.inputs.isEmpty else { return }
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            throw CameraError.cameraUnavailable
        }
        let videoInput = try AVCaptureDeviceInput(device: videoDevice)
        if videoDevice.isFocusModeSupported(.continuousAutoFocus) {
            try videoDevice.lockForConfiguration()
            videoDevice.focusMode = .continuousAutoFocus
            videoDevice.unlockForConfiguration()
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(videoInput) else { throw CameraError.cannotAddInput }
        session.addInput(videoInput)
        guard session.canAddOutput(photoOutput) else { throw CameraError.cannotAddOutput }
        session.addOutput(photoOutput)
        if photoResolution == .maximum, let largest = largestPhotoDimensions(of: videoDevice) {
            photoOutput.maxPhotoDimensions = largest
        }
    }

    private func largestPhotoDimensions(of device: AVCaptureDevice) -> CMVideoDimensions? {
        device.activeFormat.supportedMaxPhotoDimensions.max { $0.width * $0.height < $1.width * $1.height }
    }

    private func photoSettings() -> AVCapturePhotoSettings {
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = photoOutput.maxPhotoQualityPrioritization
        if photoResolution == .maximum {
            settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
        }
        return settings
    }

    /// The photo's orientation tag comes from the connection's rotation, set here just before capture.
    private func rotateConnection(to orientation: UIDeviceOrientation) {
        guard let connection = photoOutput.connection(with: .video) else { return }
        if #available(iOS 17.0, *) {
            let angle = orientation.backCameraRotationAngle
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else if let videoOrientation = AVCaptureVideoOrientation(deviceOrientation: orientation),
                  connection.isVideoOrientationSupported {
            connection.videoOrientation = videoOrientation
        }
    }

    private func run(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { continuation.resume(with: Result { try work() }) }
        }
    }

    private func run(_ work: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                work()
                continuation.resume()
            }
        }
    }
}

/// Receives one photo and hands its file data to the waiting capture. Immutable, so it is `Sendable`.
private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, Sendable {
    private let continuation: CheckedContinuation<Data, Error>
    private let finished: @Sendable () -> Void

    init(continuation: CheckedContinuation<Data, Error>, finished: @escaping @Sendable () -> Void) {
        self.continuation = continuation
        self.finished = finished
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            continuation.resume(throwing: error)
        } else if let data = photo.fileDataRepresentation() {
            continuation.resume(returning: data)
        } else {
            continuation.resume(throwing: CameraError.photoCaptureFailed)
        }
        finished()
    }
}

extension UIDeviceOrientation {
    /// Degrees to rotate the back camera's landscape sensor image so it reads upright in this orientation.
    var backCameraRotationAngle: CGFloat {
        switch self {
        case .portrait: return 90
        case .portraitUpsideDown: return 270
        case .landscapeLeft: return 0
        case .landscapeRight: return 180
        default: return 90
        }
    }
}
