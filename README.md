# ASimpleCameraKit

[![Tests](https://github.com/chuckfinca/ASimpleCameraKit/actions/workflows/tests.yml/badge.svg)](https://github.com/chuckfinca/ASimpleCameraKit/actions/workflows/tests.yml)

Camera and document scanning for iOS. One view takes several pages, finds each page's edges, straightens it, and
saves the lot. The camera beneath it works on its own too.

<p>
  <img src="docs/corners.png" width="280" alt="Four handles on the corners of a tilted page of sheet music">
  <img src="docs/pages.png" width="280" alt="The straightened pages, one under another">
</p>

## Scan pages

```swift
import ASimpleCameraKit
import ASimpleCameraKitUI

struct ScanButton: View {
    let destination: URL                              // …/My scan.pagebundle
    @StateObject private var session = PageCaptureSession()
    @State private var isScanning = false
    @State private var saveError: Error?

    var body: some View {
        Button("Scan") { isScanning = true }
            .fullScreenCover(isPresented: $isScanning) {
                PageScannerView(session: session, onCancel: { isScanning = false }, onDone: {
                    isScanning = false
                    Task {
                        do { try await session.writeBundle(to: destination) } catch { saveError = error }
                    }
                })
            }
    }
}
```

People can also add pages from Photos or Files, then retake, reorder, delete or adjust the corners. The result is a
folder of JPEGs with a manifest ([format](PAGE_BUNDLE.md)); `PageBundleView(bundle:)` shows it.

## Take one photo

```swift
CaptureCameraView(cameraService: camera,              // a CameraService
                  onCapture: { photo in save(photo.data) },
                  onCancel: { isShowingCamera = false })
```

`CaptureCameraStyle` sets the colours, icons and guidance text, and `accessories` puts your own controls beside the
shutter. For a screen of your own, use `CameraService` with `CameraPreview`.

## Install

Add `https://github.com/chuckfinca/ASimpleCameraKit` in Xcode, or in `Package.swift`:

```swift
.package(url: "https://github.com/chuckfinca/ASimpleCameraKit", .upToNextMinor(from: "0.2.1"))
```

`ASimpleCameraKit` is the camera and page processing; `ASimpleCameraKitUI` is the screens. Requires iOS 16 and
Xcode 26. Set `NSCameraUsageDescription` in your Info.plist.

## Good to know

- **The camera screen stays in portrait** while its buttons turn with the device. If your app rotates, return
  `InterfaceOrientationLock.supportedOrientations` from your app delegate.
- **The simulator has no camera** and can't find page edges, so scan from Photos there and set the corners by hand.
- Photos are 12 MP by default; change it with `PageCaptureOptions`.

Try it: open `Example/Example.xcodeproj` and run.

[MIT](LICENSE)
