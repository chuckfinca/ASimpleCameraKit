import AVFoundation
import Combine
import SwiftUI
import UIKit
import ASimpleCameraKit

/// What the camera screen tells its host. Every photo is reported and the screen stays up; the host decides what
/// comes next: close after one photo, or keep taking them as the page scanner does.
@MainActor
public protocol CaptureCameraViewControllerDelegate: AnyObject {
    /// The cancel button was tapped. The screen doesn't close itself.
    func captureCameraDidCancel(_ controller: CaptureCameraViewController)
    func captureCamera(_ controller: CaptureCameraViewController, didCapture photo: CapturedPhoto)
    /// The camera couldn't start: no camera, permission refused, or the session couldn't be set up.
    /// The shutter stays off.
    func captureCamera(_ controller: CaptureCameraViewController, didFailToStartWith error: Error)
    /// One photo failed; the camera keeps running and the shutter works again.
    func captureCamera(_ controller: CaptureCameraViewController, didFailToCaptureWith error: Error)
}

/// Where a host's own controls go. They stay still when the device turns; only the shutter and cancel button turn.
public enum CaptureCameraAccessorySlot: CaseIterable, Sendable {
    /// Top left, level with the cancel button.
    case topLeading
    /// Left of the shutter, centred on it.
    case bottomLeading
    /// Right of the shutter, centred on it.
    case bottomTrailing
}

/// A full-screen camera, held in portrait: the live picture, a shutter, a cancel button, tap to focus, and slots
/// for the host's own controls.
///
/// Only the shutter and cancel button turn with the device. On iPhone the interface is held in portrait; on iPad,
/// where an app can't do that, the screen turns itself back so it looks the same. Presented full screen with UIKit
/// it answers `.portrait` itself. Inside SwiftUI (a `.fullScreenCover`) it is never asked, so it
/// also holds `InterfaceOrientationLock` while it is up; an app that rotates returns that from its app delegate.
public final class CaptureCameraViewController: UIViewController {
    public weak var delegate: CaptureCameraViewControllerDelegate?

    /// How the screen looks. Set a new one at any time, for instance to change the guidance text; it is applied at once.
    public var style: CaptureCameraStyle {
        didSet { if isViewLoaded { applyStyle() } }
    }

    enum CameraState: Equatable {
        case starting
        case running
        case failed
    }

    private(set) var cameraState: CameraState = .starting {
        didSet { updateShutter() }
    }

    // Not private: the tests check them.
    /// Holds everything on screen, still on the glass while the interface turns around it.
    let stage = UIView()
    let focusIndicator = FocusIndicatorView()
    let activityIndicator = UIActivityIndicatorView(style: .large)
    let captureButton = UIButton(type: .system)
    let cancelButton = UIButton(type: .system)
    let guidanceLabel = UILabel()
    private(set) var accessoryContainers: [CaptureCameraAccessorySlot: UIView] = [:]

    private let cameraService: CameraServiceProtocol
    private let previewView = UIView()
    private let stageSafeArea = UILayoutGuide()
    private var stageInsets: [NSLayoutConstraint] = []
    private var interfaceTurns: NSKeyValueObservation?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var accessoryHosts: [CaptureCameraAccessorySlot: UIHostingController<AnyView>] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var holdsOrientationLock = false

    private var isCapturing = false {
        didSet {
            updateShutter()
            isCapturing ? activityIndicator.startAnimating() : activityIndicator.stopAnimating()
        }
    }

    public init(cameraService: CameraServiceProtocol, style: CaptureCameraStyle = CaptureCameraStyle()) {
        self.cameraService = cameraService
        self.style = style
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    // MARK: Orientation

    // Asked only when this controller is presented full screen with UIKit or is the window's root.
    override public var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override public var shouldAutorotate: Bool { false }
    override public var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .portrait }

    /// Stops a full-screen iPad app turning while the camera is up, so nothing shows behind its corners mid-turn.
    /// In a smaller window, or before iPadOS 26, the screen turns itself back (`holdStageStill`).
    @available(iOS 26.0, *)
    override public var prefersInterfaceOrientationLocked: Bool { true }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // SwiftUI asks before this controller is in place, so it has to be told to ask again.
        if #available(iOS 26.0, *) { setNeedsUpdateOfPrefersInterfaceOrientationLocked() }
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if holdsOrientationLock {
            holdsOrientationLock = false
            InterfaceOrientationLock.unlock()
        }
    }

    // MARK: Life cycle

    override public func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        applyStyle()
        rotateControls(to: cameraService.orientationManager.lastValidOrientation, animated: false)
        cameraService.orientationManager.$lastValidOrientation
            .receive(on: DispatchQueue.main)
            .sink { [weak self] orientation in self?.rotateControls(to: orientation, animated: true) }
            .store(in: &cancellables)
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !holdsOrientationLock {
            holdsOrientationLock = true
            InterfaceOrientationLock.lockToPortrait()
        }
        Task { await startCamera() }
    }

    override public func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        // A half turn changes no size, so it lays nothing out by itself.
        interfaceTurns = view.window?.windowScene?.observe(\.effectiveGeometry) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.view.setNeedsLayout() }
        }
    }

    override public func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        Task {
            if cameraService.captureSession.isRunning {
                await cameraService.stopSession()
            }
        }
    }

    override public func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        holdStageStill(in: view.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait)
    }

    /// Undoes the interface's rotation. Laid out inside the system's rotation animation, the two cancel out all the
    /// way through (Apple's Technical Q&A QA1890).
    func holdStageStill(in interface: UIInterfaceOrientation) {
        let isSideways = interface.isLandscape
        stage.bounds.size = isSideways ? CGSize(width: view.bounds.height, height: view.bounds.width) : view.bounds.size
        stage.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        stage.transform = Self.controlTransform(for: interface.deviceOrientation).inverted()

        let insets = traitCollection.userInterfaceIdiom == .pad ? view.safeAreaInsets.sameOnEveryEdge : view.safeAreaInsets
        for (constraint, inset) in zip(stageInsets, [insets.top, insets.left, -insets.bottom, -insets.right]) {
            constraint.constant = inset
        }
        stage.layoutIfNeeded()
        previewLayer?.frame = stage.bounds
    }

    // MARK: Accessories

    /// Puts a SwiftUI view in `slot`, or updates the one there in place, so its state survives.
    /// It is hosted on its own: it doesn't see the environment of the view that made it.
    public func setAccessory<Content: View>(_ content: Content, in slot: CaptureCameraAccessorySlot) {
        loadViewIfNeeded()
        if let host = accessoryHosts[slot] {
            host.rootView = AnyView(content)
            return
        }
        removeAccessory(in: slot)
        let host = UIHostingController(rootView: AnyView(content))
        host.view.backgroundColor = .clear
        host.sizingOptions = .intrinsicContentSize
        addChild(host)
        place(host.view, in: slot)
        host.didMove(toParent: self)
        accessoryHosts[slot] = host
    }

    /// Puts a UIKit view in `slot`, replacing what was there. It is sized by its own constraints or intrinsic size.
    public func setAccessory(_ accessory: UIView, in slot: CaptureCameraAccessorySlot) {
        loadViewIfNeeded()
        removeAccessory(in: slot)
        place(accessory, in: slot)
    }

    public func removeAccessory(in slot: CaptureCameraAccessorySlot) {
        if let host = accessoryHosts.removeValue(forKey: slot) {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        accessoryContainers[slot]?.subviews.forEach { $0.removeFromSuperview() }
    }

    private func place(_ accessory: UIView, in slot: CaptureCameraAccessorySlot) {
        guard let container = accessoryContainers[slot] else { return }
        accessory.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(accessory)
        NSLayoutConstraint.activate([
            accessory.topAnchor.constraint(equalTo: container.topAnchor),
            accessory.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            accessory.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            accessory.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
    }

    // MARK: Camera

    /// Prepares the camera, then shows its picture and starts it. Run on every appearance, as preparing twice is
    /// harmless and a camera stopped on disappearing must start again.
    func startCamera() async {
        do {
            try await cameraService.prepareSession()
            setupPreviewLayer()
            if !cameraService.captureSession.isRunning {
                await cameraService.startSession()
                holdPreviewInPortrait()
            }
            cameraState = .running
        } catch {
            cameraState = .failed
            delegate?.captureCamera(self, didFailToStartWith: error)
        }
    }

    /// One photo, reported to the delegate. Ignored until the camera runs and while a photo is being taken.
    func capture() async {
        guard cameraState == .running, !isCapturing else { return }
        isCapturing = true
        do {
            let data = try await cameraService.capturePhotoData()
            isCapturing = false
            delegate?.captureCamera(self, didCapture: CapturedPhoto(data: data))
        } catch {
            isCapturing = false
            delegate?.captureCamera(self, didFailToCaptureWith: error)
        }
    }

    private func setupPreviewLayer() {
        guard previewLayer == nil else { return }
        let layer = AVCaptureVideoPreviewLayer(session: cameraService.captureSession)
        layer.videoGravity = .resizeAspectFill
        layer.frame = stage.bounds
        previewView.layer.addSublayer(layer)
        previewLayer = layer
        holdPreviewInPortrait()
    }

    /// The stage is always in portrait, so the picture is too. The back camera's sensor is landscape: 90 degrees
    /// turns it to portrait (iOS 17's angle for the deprecated `.portrait`).
    private func holdPreviewInPortrait() {
        guard let connection = previewLayer?.connection else { return }
        if #available(iOS 17.0, *) {
            if connection.isVideoRotationAngleSupported(90) && connection.videoRotationAngle != 90 {
                connection.videoRotationAngle = 90
            }
        } else if connection.isVideoOrientationSupported && connection.videoOrientation != .portrait {
            connection.videoOrientation = .portrait
        }
    }

    // MARK: Rotation

    /// The turn that makes a control read upright when the device is held in `orientation`.
    static func controlTransform(for orientation: UIDeviceOrientation) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: orientation.rotationAngleRadians)
    }

    func rotateControls(to orientation: UIDeviceOrientation, animated: Bool) {
        let transform = Self.controlTransform(for: orientation)
        // Only these two; the round shutter makes its icon the one thing seen to turn.
        let controls = [captureButton, cancelButton]
        let turn = { controls.forEach { $0.transform = transform } }
        if animated {
            UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseInOut, animations: turn)
        } else {
            turn()
        }
    }

    // MARK: Actions

    @objc private func captureTapped() {
        Task { await capture() }
    }

    @objc private func cancelTapped() {
        delegate?.captureCameraDidCancel(self)
    }

    @objc private func previewTapped(_ gesture: UITapGestureRecognizer) {
        guard let previewLayer else { return }
        let point = gesture.location(in: previewView)
        cameraService.focus(at: point, in: previewLayer)
        focusIndicator.show(at: point)
    }

    // MARK: Building the screen

    private func updateShutter() {
        captureButton.isEnabled = !isCapturing && cameraState != .failed
        captureButton.alpha = cameraState == .failed ? 0.3 : 1
    }

    private var shutterConstraints: [NSLayoutConstraint] = []

    private func applyStyle() {
        view.backgroundColor = style.backgroundColor
        view.tintColor = style.tintColor
        activityIndicator.color = style.spinnerColor
        applyCancelButtonStyle(style.cancelButton)
        applyShutterStyle(style.shutter)
        applyGuidanceStyle(style.guidance)
        focusIndicator.apply(style.focusIndicator)
    }

    private func applyCancelButtonStyle(_ cancel: CaptureCameraStyle.CancelButton) {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
        config.baseBackgroundColor = cancel.backgroundColor
        config.baseForegroundColor = cancel.color
        config.image = cancel.icon.image
        cancelButton.configuration = config
        cancelButton.accessibilityLabel = cancel.accessibilityLabel
    }

    private func applyShutterStyle(_ shutter: CaptureCameraStyle.Shutter) {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = shutter.fillColor
        config.baseForegroundColor = shutter.iconColor
        config.cornerStyle = .capsule
        config.image = shutter.icon?.image
        captureButton.configuration = config
        captureButton.layer.borderColor = shutter.borderColor.cgColor
        captureButton.layer.borderWidth = shutter.borderWidth
        captureButton.layer.cornerRadius = shutter.diameter / 2
        captureButton.accessibilityLabel = shutter.accessibilityLabel
        NSLayoutConstraint.deactivate(shutterConstraints)
        shutterConstraints = [
            captureButton.widthAnchor.constraint(equalToConstant: shutter.diameter),
            captureButton.heightAnchor.constraint(equalToConstant: shutter.diameter),
        ]
        NSLayoutConstraint.activate(shutterConstraints)
    }

    private func applyGuidanceStyle(_ guidance: CaptureCameraStyle.Guidance) {
        guidanceLabel.text = guidance.text
        guidanceLabel.isHidden = guidance.text == nil
        guidanceLabel.font = guidance.font
        guidanceLabel.textColor = guidance.textColor
        guidanceLabel.backgroundColor = guidance.backgroundColor
        guidanceLabel.layer.cornerRadius = guidance.cornerRadius
    }

    private func setupUI() {
        view.addSubview(stage)
        stage.addLayoutGuide(stageSafeArea)
        stageInsets = [
            stageSafeArea.topAnchor.constraint(equalTo: stage.topAnchor),
            stageSafeArea.leftAnchor.constraint(equalTo: stage.leftAnchor),
            stageSafeArea.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
            stageSafeArea.rightAnchor.constraint(equalTo: stage.rightAnchor),
        ]
        NSLayoutConstraint.activate(stageInsets)

        previewView.translatesAutoresizingMaskIntoConstraints = false
        stage.addSubview(previewView)
        previewView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(previewTapped(_:))))

        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.accessibilityIdentifier = "captureCameraCancel"
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        stage.addSubview(cancelButton)

        captureButton.translatesAutoresizingMaskIntoConstraints = false
        captureButton.accessibilityIdentifier = "captureCameraShutter"
        captureButton.addTarget(self, action: #selector(captureTapped), for: .touchUpInside)
        stage.addSubview(captureButton)

        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.hidesWhenStopped = true
        stage.addSubview(activityIndicator)

        guidanceLabel.textAlignment = .center
        guidanceLabel.clipsToBounds = true
        guidanceLabel.translatesAutoresizingMaskIntoConstraints = false
        stage.addSubview(guidanceLabel)

        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: stage.topAnchor),
            previewView.bottomAnchor.constraint(equalTo: stage.bottomAnchor),
            previewView.leadingAnchor.constraint(equalTo: stage.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: stage.trailingAnchor),
            cancelButton.topAnchor.constraint(equalTo: stageSafeArea.topAnchor),
            cancelButton.trailingAnchor.constraint(equalTo: stageSafeArea.trailingAnchor, constant: -20),
            captureButton.centerXAnchor.constraint(equalTo: stageSafeArea.centerXAnchor),
            captureButton.bottomAnchor.constraint(equalTo: stageSafeArea.bottomAnchor, constant: -20),
            activityIndicator.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            guidanceLabel.bottomAnchor.constraint(equalTo: captureButton.topAnchor, constant: -30),
            guidanceLabel.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            guidanceLabel.heightAnchor.constraint(equalToConstant: 44),
            guidanceLabel.leadingAnchor.constraint(equalTo: stage.leadingAnchor, constant: 20),
            guidanceLabel.trailingAnchor.constraint(equalTo: stage.trailingAnchor, constant: -20),
        ])

        setupAccessoryContainers()
        stage.addSubview(focusIndicator)
    }

    private func setupAccessoryContainers() {
        for slot in CaptureCameraAccessorySlot.allCases {
            let container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
            stage.addSubview(container)
            accessoryContainers[slot] = container
        }
        // The containers have no size of their own; whatever is put in them sizes them.
        let topLeading = accessoryContainers[.topLeading]!
        let bottomLeading = accessoryContainers[.bottomLeading]!
        let bottomTrailing = accessoryContainers[.bottomTrailing]!
        NSLayoutConstraint.activate([
            topLeading.topAnchor.constraint(equalTo: stageSafeArea.topAnchor),
            topLeading.leadingAnchor.constraint(equalTo: stageSafeArea.leadingAnchor, constant: 20),
            bottomLeading.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
            bottomLeading.leadingAnchor.constraint(equalTo: stageSafeArea.leadingAnchor, constant: 20),
            bottomTrailing.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
            bottomTrailing.trailingAnchor.constraint(equalTo: stageSafeArea.trailingAnchor, constant: -20),
        ])
    }
}

extension UIInterfaceOrientation {
    /// How the device is held when the interface reads upright this way. UIKit names the two landscapes oppositely.
    var deviceOrientation: UIDeviceOrientation {
        switch self {
        case .landscapeLeft: .landscapeRight
        case .landscapeRight: .landscapeLeft
        case .portraitUpsideDown: .portraitUpsideDown
        default: .portrait
        }
    }
}

private extension UIEdgeInsets {
    /// The status bar and home indicator move round the glass as an iPad turns; the controls shouldn't.
    var sameOnEveryEdge: UIEdgeInsets {
        let largest = max(top, left, bottom, right)
        return UIEdgeInsets(top: largest, left: largest, bottom: largest, right: largest)
    }
}
