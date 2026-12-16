import UIKit

/// One photo from a `CaptureCameraViewController`.
public struct CapturedPhoto: Sendable {
    /// The file the camera wrote (HEIC or JPEG). Its pixels are as the sensor reads them; its orientation tag says
    /// how to turn them upright. This is what `PageInput.data` takes.
    public let data: Data

    public init(data: Data) {
        self.data = data
    }

    /// The same photo as `CameraService.capturedImage` publishes it. Nil if the data isn't an image.
    public var image: UIImage? { UIImage(data: data) }
}
