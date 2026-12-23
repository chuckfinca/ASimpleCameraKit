import AVFoundation
import Combine
import SwiftUI
import XCTest
@testable import ASimpleCameraKit
@testable import ASimpleCameraKitUI

/// The shared camera screen without a camera: a fake service stands in, so these test the screen's own work
/// (style, accessory slots, rotation, reporting each photo), not the live picture, focus or the portrait lock on
/// a device.
@MainActor
final class CaptureCameraTests: XCTestCase {
    private var camera: FakeCameraService!
    private var recorder: DelegateRecorder!
    private var controller: CaptureCameraViewController!

    override func setUp() async throws {
        camera = FakeCameraService()
        recorder = DelegateRecorder()
        controller = CaptureCameraViewController(cameraService: camera)
        controller.delegate = recorder
        controller.loadViewIfNeeded()
    }

    // MARK: Style

    func testTheDefaultStyle() {
        let style = CaptureCameraStyle()
        XCTAssertEqual(style.backgroundColor, .black)
        XCTAssertNil(style.tintColor)
        XCTAssertEqual(style.spinnerColor, .white)

        XCTAssertEqual(style.cancelButton.color, .white)
        XCTAssertEqual(style.cancelButton.backgroundColor, .clear)
        guard case .symbol("xmark", 20, .medium) = style.cancelButton.icon else { return XCTFail("cancel icon") }

        XCTAssertEqual(style.shutter.diameter, 70)
        XCTAssertEqual(style.shutter.fillColor, .white)
        XCTAssertEqual(style.shutter.borderColor, .white)
        XCTAssertEqual(style.shutter.borderWidth, 4)
        XCTAssertEqual(style.shutter.iconColor, .black)
        guard case .symbol("camera.fill", 28, .medium)? = style.shutter.icon else { return XCTFail("shutter icon") }

        XCTAssertNil(style.guidance.text)
        XCTAssertEqual(style.guidance.font, .systemFont(ofSize: 17))
        XCTAssertEqual(style.guidance.textColor, .white)
        XCTAssertEqual(style.guidance.backgroundColor, UIColor.black.withAlphaComponent(0.5))
        XCTAssertEqual(style.guidance.cornerRadius, 10)

        XCTAssertEqual(style.focusIndicator.color, .systemYellow)
        XCTAssertEqual(style.focusIndicator.size, 70)
        XCTAssertEqual(style.focusIndicator.cornerLength, 15)
        XCTAssertEqual(style.focusIndicator.lineWidth, 1.5)
    }

    func testTheDefaultStyleIsAppliedToTheViews() {
        XCTAssertEqual(controller.view.backgroundColor, .black)
        XCTAssertTrue(controller.guidanceLabel.isHidden)
        XCTAssertEqual(controller.captureButton.layer.cornerRadius, 35)
        XCTAssertEqual(controller.captureButton.layer.borderWidth, 4)
        XCTAssertEqual(controller.cancelButton.accessibilityLabel, "Cancel")
        XCTAssertEqual(controller.focusIndicator.bounds.size, CGSize(width: 70, height: 70))
    }

    func testANewStyleIsAppliedToTheViewsWhileTheScreenIsUp() throws {
        let shutterImage = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        var style = CaptureCameraStyle(backgroundColor: .darkGray, tintColor: .systemPink, spinnerColor: .systemGreen)
        style.cancelButton = .init(icon: .symbol("chevron.down", pointSize: 18), color: .systemRed,
                                   backgroundColor: .systemBlue, accessibilityLabel: "Close")
        style.shutter = .init(diameter: 80, fillColor: .systemYellow, borderColor: .systemOrange, borderWidth: 6,
                              icon: .image(shutterImage), iconColor: .systemPurple, accessibilityLabel: "Take page")
        style.guidance = .init(text: "Frame the card", font: .boldSystemFont(ofSize: 13), textColor: .systemTeal,
                               backgroundColor: .systemIndigo, cornerRadius: 4)
        style.focusIndicator = .init(color: .systemMint, size: 90, cornerLength: 20, lineWidth: 3)

        controller.style = style

        XCTAssertEqual(controller.view.backgroundColor, .darkGray)
        XCTAssertEqual(controller.view.tintColor, .systemPink)
        XCTAssertEqual(controller.activityIndicator.color, .systemGreen)

        let cancel = try XCTUnwrap(controller.cancelButton.configuration)
        XCTAssertEqual(cancel.baseForegroundColor, .systemRed)
        XCTAssertEqual(cancel.baseBackgroundColor, .systemBlue)
        XCTAssertNotNil(cancel.image)
        XCTAssertEqual(controller.cancelButton.accessibilityLabel, "Close")

        let shutter = try XCTUnwrap(controller.captureButton.configuration)
        XCTAssertEqual(shutter.baseBackgroundColor, .systemYellow)
        XCTAssertEqual(shutter.baseForegroundColor, .systemPurple)
        XCTAssertTrue(shutter.image === shutterImage)
        XCTAssertEqual(controller.captureButton.layer.borderColor, UIColor.systemOrange.cgColor)
        XCTAssertEqual(controller.captureButton.layer.borderWidth, 6)
        XCTAssertEqual(controller.captureButton.layer.cornerRadius, 40)
        XCTAssertEqual(controller.captureButton.accessibilityLabel, "Take page")
        controller.view.layoutIfNeeded()
        XCTAssertEqual(controller.captureButton.bounds.size, CGSize(width: 80, height: 80))

        XCTAssertFalse(controller.guidanceLabel.isHidden)
        XCTAssertEqual(controller.guidanceLabel.text, "Frame the card")
        XCTAssertEqual(controller.guidanceLabel.font, .boldSystemFont(ofSize: 13))
        XCTAssertEqual(controller.guidanceLabel.textColor, .systemTeal)
        XCTAssertEqual(controller.guidanceLabel.backgroundColor, .systemIndigo)
        XCTAssertEqual(controller.guidanceLabel.layer.cornerRadius, 4)

        XCTAssertEqual(controller.focusIndicator.bounds.size, CGSize(width: 90, height: 90))
        let brackets = try XCTUnwrap(controller.focusIndicator.layer.sublayers?.first as? CAShapeLayer)
        XCTAssertEqual(brackets.strokeColor, UIColor.systemMint.cgColor)
        XCTAssertEqual(brackets.lineWidth, 3)
    }

    func testAStyleWithoutAShutterIconDrawsAPlainDisc() {
        var style = CaptureCameraStyle()
        style.shutter.icon = nil
        controller.style = style
        XCTAssertNil(controller.captureButton.configuration?.image)
    }

    // MARK: Accessories

    func testASwiftUIAccessoryIsHostedAndUpdatedInPlace() throws {
        controller.setAccessory(Text("1 page"), in: .bottomLeading)
        let container = try XCTUnwrap(controller.accessoryContainers[.bottomLeading])
        XCTAssertEqual(container.subviews.count, 1)
        XCTAssertEqual(controller.children.count, 1)
        let hostedView = container.subviews[0]

        controller.setAccessory(Text("2 pages"), in: .bottomLeading)

        XCTAssertEqual(controller.children.count, 1)
        XCTAssertTrue(container.subviews[0] === hostedView, "updating should keep the hosting view, and its state")
    }

    func testAUIKitAccessoryReplacesAHostedOne() throws {
        controller.setAccessory(Text("Done"), in: .bottomTrailing)
        let button = UIButton(type: .system)
        controller.setAccessory(button, in: .bottomTrailing)

        let container = try XCTUnwrap(controller.accessoryContainers[.bottomTrailing])
        XCTAssertEqual(container.subviews, [button])
        XCTAssertTrue(controller.children.isEmpty)

        controller.removeAccessory(in: .bottomTrailing)
        XCTAssertTrue(container.subviews.isEmpty)
    }

    func testEverySlotHasAPlace() {
        XCTAssertEqual(Set(controller.accessoryContainers.keys), Set(CaptureCameraAccessorySlot.allCases))
    }

    // MARK: Rotation

    func testEachOrientationTurnsTheControlsUpright() {
        func angle(_ orientation: UIDeviceOrientation) -> CGFloat {
            let transform = CaptureCameraViewController.controlTransform(for: orientation)
            return atan2(transform.b, transform.a)
        }
        XCTAssertEqual(angle(.portrait), 0, accuracy: 0.0001)
        XCTAssertEqual(angle(.landscapeLeft), .pi / 2, accuracy: 0.0001)
        XCTAssertEqual(angle(.landscapeRight), -.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(abs(angle(.portraitUpsideDown)), .pi, accuracy: 0.0001)
        XCTAssertEqual(angle(.faceUp), 0, accuracy: 0.0001)
    }

    func testOnlyTheShutterAndCancelButtonTurnAccessoriesStayStill() {
        for slot in CaptureCameraAccessorySlot.allCases {
            controller.setAccessory(Text("Accessory"), in: slot)
        }
        controller.rotateControls(to: .landscapeLeft, animated: false)

        let expected = CaptureCameraViewController.controlTransform(for: .landscapeLeft)
        XCTAssertEqual(controller.captureButton.transform, expected)
        XCTAssertEqual(controller.cancelButton.transform, expected)
        for slot in CaptureCameraAccessorySlot.allCases {
            XCTAssertEqual(controller.accessoryContainers[slot]?.transform, .identity, "\(slot)")
        }
    }

    /// An iPad's interface turns whatever the app says, so the screen must turn back.
    func testTheScreenStaysStillOnTheGlassWhicheverWayTheInterfaceTurns() {
        let device = CGSize(width: 800, height: 1200)
        var shutterOnTheGlass: Set<[Int]> = []
        for interface in [UIInterfaceOrientation.portrait, .landscapeLeft, .landscapeRight, .portraitUpsideDown] {
            controller.view.frame.size = interface.isLandscape ? CGSize(width: 1200, height: 800) : device
            controller.holdStageStill(in: interface)
            XCTAssertEqual(controller.stage.bounds.size, device)

            let shutter = controller.stage.convert(controller.captureButton.center, to: controller.view)
            let onTheGlass = switch interface {
            case .landscapeRight: CGPoint(x: 800 - shutter.y, y: shutter.x)
            case .landscapeLeft: CGPoint(x: shutter.y, y: 1200 - shutter.x)
            case .portraitUpsideDown: CGPoint(x: 800 - shutter.x, y: 1200 - shutter.y)
            default: shutter
            }
            shutterOnTheGlass.insert([Int(onTheGlass.x.rounded()), Int(onTheGlass.y.rounded())])
        }
        XCTAssertEqual(shutterOnTheGlass.count, 1, "\(shutterOnTheGlass)")
    }

    // MARK: Capture

    func testEveryPhotoIsReportedAndTheScreenStaysReady() async {
        camera.photos = [Data([1]), Data([2]), Data([3])]
        await controller.startCamera()
        XCTAssertEqual(controller.cameraState, .running)
        XCTAssertTrue(camera.isRunning)

        await controller.capture()
        await controller.capture()
        await controller.capture()

        XCTAssertEqual(recorder.photos.map(\.data), [Data([1]), Data([2]), Data([3])])
        XCTAssertTrue(controller.captureButton.isEnabled)
        XCTAssertTrue(camera.isRunning, "the screen doesn't stop the camera after a photo")
        XCTAssertFalse(recorder.cancelled)
    }

    func testAFailedPhotoIsReportedAndTheShutterWorksAgain() async {
        camera.photos = []
        await controller.startCamera()

        await controller.capture()

        XCTAssertEqual(recorder.captureErrors.count, 1)
        XCTAssertTrue(controller.captureButton.isEnabled)
        camera.photos = [Data([7])]
        await controller.capture()
        XCTAssertEqual(recorder.photos.map(\.data), [Data([7])])
    }

    func testACameraThatCannotStartIsReportedAndTheShutterIsOff() async {
        camera.prepareError = CameraError.cameraUnavailable

        await controller.startCamera()
        await controller.capture()

        XCTAssertEqual(recorder.startErrors.count, 1)
        XCTAssertEqual(controller.cameraState, .failed)
        XCTAssertFalse(controller.captureButton.isEnabled)
        XCTAssertEqual(camera.captureCount, 0)
    }

    func testTheShutterDoesNothingBeforeTheCameraRuns() async {
        await controller.capture()
        XCTAssertEqual(camera.captureCount, 0)
        XCTAssertTrue(recorder.photos.isEmpty)
    }

    func testTheSwiftUIWrapperPassesEachPhotoOn() async {
        var photos: [Data] = []
        let view = CaptureCameraView(cameraService: camera, onCapture: { photos.append($0.data) }, onCancel: {})
        let coordinator = view.makeCoordinator()
        controller.delegate = coordinator
        camera.photos = [Data([4]), Data([5])]
        await controller.startCamera()

        await controller.capture()
        await controller.capture()

        XCTAssertEqual(photos, [Data([4]), Data([5])])
    }

    func testACapturedPhotoGivesAnImage() throws {
        let data = TestImages.jpegData(TestImages.plain(width: 40, height: 30))
        let image = try XCTUnwrap(CapturedPhoto(data: data).image)
        XCTAssertEqual(image.size, CGSize(width: 40, height: 30))
    }

    // MARK: Portrait

    func testTheCameraScreenAsksForPortraitWhenPresented() {
        XCTAssertEqual(controller.supportedInterfaceOrientations, .portrait)
        XCTAssertEqual(controller.preferredInterfaceOrientationForPresentation, .portrait)
        XCTAssertEqual(controller.modalPresentationStyle, .fullScreen)
    }

    func testTheCameraScreenHoldsTheOrientationLockWhileItIsUp() {
        XCTAssertFalse(InterfaceOrientationLock.isLocked)
        XCTAssertEqual(InterfaceOrientationLock.supportedOrientations, .all)

        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
        XCTAssertEqual(InterfaceOrientationLock.supportedOrientations, .portrait)

        // Appearing again (after a full-screen picker, say) doesn't take a second hold.
        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
        controller.beginAppearanceTransition(false, animated: false)
        controller.endAppearanceTransition()
        XCTAssertEqual(InterfaceOrientationLock.supportedOrientations, .all)
        XCTAssertFalse(InterfaceOrientationLock.isLocked)
    }

    func testTheLockHoldsUntilEveryHolderHasLetGo() {
        InterfaceOrientationLock.lockToPortrait()
        InterfaceOrientationLock.lockToPortrait()
        InterfaceOrientationLock.unlock()
        XCTAssertEqual(InterfaceOrientationLock.supportedOrientations, .portrait)
        InterfaceOrientationLock.unlock()
        XCTAssertEqual(InterfaceOrientationLock.supportedOrientations, .all)
        InterfaceOrientationLock.unlock()
        XCTAssertFalse(InterfaceOrientationLock.isLocked, "an extra unlock does nothing")
    }
}

// MARK: - Fakes

@MainActor
private final class FakeCameraService: CameraServiceProtocol {
    let captureSession = AVCaptureSession()
    let capturedImage = CurrentValueSubject<UIImage?, Never>(nil)
    let deviceOrientation = CurrentValueSubject<UIDeviceOrientation, Never>(.portrait)
    let isSessionRunning = CurrentValueSubject<Bool, Never>(false)
    let error = CurrentValueSubject<Error?, Never>(nil)
    let orientationManager = OrientationManager()

    var prepareError: Error?
    /// Handed out one per capture; a capture with none left fails.
    var photos: [Data] = []
    private(set) var captureCount = 0
    private(set) var isRunning = false

    func checkPermissions() async -> Bool { true }
    func clearCapturedImage() { capturedImage.send(nil) }

    func prepareSession() async throws {
        if let prepareError { throw prepareError }
    }

    func startSession() async { isRunning = true }
    func stopSession() async { isRunning = false }

    func capturePhoto() async throws {
        capturedImage.send(UIImage(data: try await capturePhotoData()))
    }

    func capturePhotoData() async throws -> Data {
        captureCount += 1
        guard !photos.isEmpty else { throw CameraError.photoCaptureFailed }
        return photos.removeFirst()
    }

    func getCurrentOrientation() -> UIDeviceOrientation { .portrait }
    func focus(at point: CGPoint, in previewLayer: AVCaptureVideoPreviewLayer) {}
}

@MainActor
private final class DelegateRecorder: CaptureCameraViewControllerDelegate {
    private(set) var photos: [CapturedPhoto] = []
    private(set) var startErrors: [Error] = []
    private(set) var captureErrors: [Error] = []
    private(set) var cancelled = false

    func captureCameraDidCancel(_ controller: CaptureCameraViewController) { cancelled = true }
    func captureCamera(_ controller: CaptureCameraViewController, didCapture photo: CapturedPhoto) { photos.append(photo) }
    func captureCamera(_ controller: CaptureCameraViewController, didFailToStartWith error: Error) { startErrors.append(error) }
    func captureCamera(_ controller: CaptureCameraViewController, didFailToCaptureWith error: Error) { captureErrors.append(error) }
}
