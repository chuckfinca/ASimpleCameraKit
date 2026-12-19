# ASimpleCameraKit

A modern, lightweight Swift Package for iOS camera functionality with robust orientation handling and optional SwiftUI UI components.

## Features

### Core Camera Functionality
- 🎥 **Simple Camera Service** - Easy-to-use async/await camera operations
- 📸 **Photo Capture** - High-quality photo capture with metadata preservation
- 🔄 **Session Management** - Automatic session lifecycle management
- 🛡️ **Permission Handling** - Built-in camera permission checking
- ⚠️ **Error Handling** - Comprehensive error types with localized descriptions

### Advanced Orientation Management
- 🧭 **Core Motion Integration** - Accurate device orientation tracking using accelerometer
- 📱 **Discrete & Continuous Rotation** - Support for both step-based and smooth rotation
- 🎯 **Capture Orientation** - Proper EXIF metadata for photo orientation
- 🔄 **Real-time Updates** - Combine publishers for reactive orientation updates

### Optional UI Components
- 🎨 **SwiftUI Components** - Ready-to-use UI elements
- 🔄 **Device Rotation Modifier** - Rotate UI elements while keeping app locked to portrait
- ⏳ **Loading Overlay** - Customizable loading spinner component
- 📱 **Native iOS Behavior** - Mimics the native Camera app's interface rotation

### Shared camera screen
- **CaptureCameraViewController** (UI) - The full-screen camera from ContactCapture: live picture, shutter, cancel, tap to focus, a shutter and cancel button that turn with the device; reports every photo and lets the app decide what's next
- **CaptureCameraStyle** (UI) - Its look, ContactCapture's by default; **accessory slots** for an app's own controls
- **InterfaceOrientationLock** (UI) - Keeps the camera screen in portrait in an app that rotates

### Multi-page capture
- **PageCaptureSession** - Ordered pages: add, retake, delete, reorder; processed one at a time off the main thread
- **PageImageProcessor** - Upright pixels, page finding (Vision document segmentation), perspective correction, sRGB JPEG
- **PageBundle** - Writes and reads page bundles; the format is specified in [PAGE_BUNDLE.md](PAGE_BUNDLE.md)
- **PageScannerView / PageReviewView / PageBundleView** (UI) - Camera with Photos and Files import, review, and a bundle viewer
- **PageCornerEditor** (UI) - Drag a page's four corners over the photo; the page is straightened to them
- **PageCaptureOptions / PhotoResolution** - The camera's photo size (12 MP by default), asked of AVFoundation, not scaled afterwards

Page finding returns nil on the simulator, where the segmentation model's answers are wrong.

## Requirements

- iOS 16.0+
- Swift 6 (swift-tools 6.0; the package builds in the Swift 6 language mode)
- Xcode 16.0+

## Installation

### Swift Package Manager

Add ASimpleCameraKit to your project using Xcode:

1. File → Add Package Dependencies
2. Enter the repository URL: `https://github.com/chuckfinca/ASimpleCameraKit`
3. Choose "Up to Next Minor Version" from 0.1.0 (before 1.0, a minor version may change the API)

Or add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/chuckfinca/ASimpleCameraKit", .upToNextMinor(from: "0.1.0"))
]
```

Then add the products to your target:

```swift
.target(
    name: "YourApp",
    dependencies: [
        .product(name: "ASimpleCameraKit", package: "ASimpleCameraKit"),
        .product(name: "ASimpleCameraKitUI", package: "ASimpleCameraKit"), // Optional UI components
    ]
)
```

## Quick Start

### Basic Camera Implementation

```swift
import SwiftUI
import ASimpleCameraKit

struct CameraView: View {
    @StateObject private var cameraService = CameraService()
    @State private var showingError = false
    
    var body: some View {
        ZStack {
            // Camera preview
            CameraPreviewView(session: cameraService.captureSession)
                .ignoresSafeArea()
            
            VStack {
                Spacer()
                
                // Capture button
                Button {
                    Task {
                        do {
                            try await cameraService.capturePhoto()
                        } catch {
                            showingError = true
                        }
                    }
                } label: {
                    Circle()
                        .fill(.white)
                        .frame(width: 70, height: 70)
                        .overlay(
                            Circle()
                                .stroke(.black, lineWidth: 2)
                                .frame(width: 60, height: 60)
                        )
                }
                .padding(.bottom, 50)
            }
        }
        .task {
            do {
                try await cameraService.prepareSession()
                await cameraService.startSession()
            } catch {
                showingError = true
            }
        }
        .cameraErrorAlert(
            isPresented: $showingError,
            error: cameraService.error.value
        )
    }
}

// Camera preview view using AVCaptureVideoPreviewLayer
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        if let layer = uiView.layer.sublayers?.first as? AVCaptureVideoPreviewLayer {
            layer.frame = uiView.bounds
        }
    }
}
```

### Accessing Captured Images

The camera service provides a Combine publisher for captured images:

```swift
struct CapturedImageView: View {
    @StateObject private var cameraService = CameraService()
    @State private var capturedImage: UIImage?
    
    var body: some View {
        VStack {
            if let image = capturedImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                
                Button("Clear") {
                    cameraService.clearCapturedImage()
                }
            } else {
                Text("No image captured")
            }
        }
        .onReceive(cameraService.capturedImage) { image in
            capturedImage = image
        }
    }
}
```

## UI Components

ASimpleCameraKit also provides an optional set of SwiftUI components to build a robust camera interface quickly. To use them, add the `ASimpleCameraKitUI` product to your target dependencies.

```swift
import ASimpleCameraKitUI
```

### Available Components

#### Shared camera screen (CaptureCameraViewController)

The camera screen ContactCapture took a long time to get right, shared so every app gets the same behaviour: a
black, full-screen live picture held in portrait, a round 70 pt shutter, a cancel button at the top right, a
spinner while a photo is taken, tap to focus with yellow corner brackets, an optional guidance band above the
shutter, and a shutter and cancel button that turn with the device (0.3 s) while the screen and everything else on it
stay put, as in ContactCapture.

It reports to its delegate and never closes itself: each photo (`CapturedPhoto`, with the camera's file `data`
and a `UIImage` `image`), cancel, a camera that couldn't start (no camera, permission refused), and a photo that
failed. A one-photo app dismisses on the first photo; a scanner keeps taking them.

**Skinning.** `CaptureCameraStyle` is one value holding everything the screen draws. Its defaults reproduce
ContactCapture's look exactly; change only what you need. Set a new style on the controller (or pass a new one
to `CaptureCameraView`) at any time and it is applied at once. Style is looks only: the camera session, portrait
lock, rotation, focus and capture behave the same in every skin, and an app's own controls go in accessory slots.

| Part | Fields (default) |
|---|---|
| Screen | `backgroundColor` (black), `tintColor` (nil: the app's; UIKit accessories inherit it), `spinnerColor` (white) |
| `cancelButton` | `icon` (`.symbol("xmark", pointSize: 20)`), `color` (white), `backgroundColor` (clear), `accessibilityLabel` |
| `shutter` | `diameter` (70), `fillColor` (white), `borderColor` (white), `borderWidth` (4), `icon` (`.symbol("camera.fill", pointSize: 28)`, nil for a plain disc), `iconColor` (black), `accessibilityLabel` |
| `guidance` | `text` (nil hides the caption), `font` (system 17), `textColor` (white), `backgroundColor` (black at 50%), `cornerRadius` (10) |
| `focusIndicator` | `color` (system yellow), `size` (70), `cornerLength` (15), `lineWidth` (1.5) |

An icon is `.symbol(name, pointSize:, weight:)` or `.image(UIImage)`.

```swift
var style = CaptureCameraStyle()
style.backgroundColor = .black
style.guidance.text = "Fill the frame with the card"
style.guidance.font = .preferredFont(forTextStyle: .headline)
style.shutter.fillColor = .systemYellow
style.shutter.icon = .image(UIImage(named: "ShutterGlyph")!)
style.cancelButton.icon = .symbol("chevron.down", pointSize: 20)
style.focusIndicator.color = .systemTeal

camera.style = style   // applied at once, also while the screen is up
```

**Accessories.** Three slots take an app's own controls. They stay still when the device turns; only the shutter and cancel button turn, as in ContactCapture:
`.topLeading` (level with cancel), `.bottomLeading` and `.bottomTrailing` (beside the shutter, centred on it).
Put a UIKit view or a SwiftUI view in one; a SwiftUI view set again is updated in place. Accessories are hosted
on their own, so they don't see the environment of the view that made them: set their colours yourself.

```swift
let camera = CaptureCameraViewController(cameraService: cameraService, style: style)
camera.delegate = self
camera.setAccessory(locationButton, in: .topLeading)                 // UIKit
camera.setAccessory(PageCountBadge(count: 3), in: .bottomLeading)    // SwiftUI
present(camera, animated: true)                                      // full screen, held in portrait
```

From SwiftUI use `CaptureCameraView`, for instance in a `.fullScreenCover`:

```swift
.fullScreenCover(isPresented: $showsCamera) {
    CaptureCameraView(cameraService: camera, style: style,
                      accessories: [.bottomTrailing: AnyView(doneButton)],
                      onCapture: { photo in photos.append(photo.data) },
                      onCancel: { showsCamera = false },
                      onFailToStart: { error in showsCamera = false })
}
```

**Portrait in an app that rotates.** The camera screen stays in portrait while its controls turn. UIKit asks a
view controller for its orientations only if it is the window's root or presented full screen with UIKit;
SwiftUI's `.fullScreenCover` presents its own hosting controller, so the camera inside it is never asked. The app
delegate is always asked, so the camera holds `InterfaceOrientationLock` while it is up, and an app that rotates
returns the lock from its delegate:

```swift
@main
struct MyApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    // ...
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        InterfaceOrientationLock.supportedOrientations   // .all (the app's own) unless the camera is up
    }
}
```

A portrait-only app (ContactCapture) needs nothing. On iPad an app that takes part in multitasking (all
orientations, no `UIRequiresFullScreen`) is not locked; the lock is for iPhone.

`PageScannerView` is built on this screen: the Photos/Files menu at the top left, the last page's thumbnail (with
the page count, opening the review) at the bottom left, and Done at the bottom right.

**Page thumbnails.** `PageThumbnail(url:maxPixelSize:)`, used by the scanner, the review and `PageBundleView`, reads
a page image off the main thread. Until it is read it shows a blank sheet in a page's shape with two faint staves,
and the image fades in over it; if the image can't be read (no file, not an image) it shows the sheet with a symbol
and stays so, and Debug builds log why (subsystem `ASimpleCameraKit`, category `PageThumbnail`). Images read are kept
in memory (`PageThumbnailLoader`, an `NSCache` keyed by file and size, checked against the file's modification date),
so a list scrolled back shows them at once. Skin it for a screen with `.pageThumbnailStyle(_:)`:

| `PageThumbnailStyle` field | Default |
|---|---|
| `paperColor` | warm off-white; dim grey in dark mode |
| `staffLineColor`, `showsStaffLines` | primary at 12 %, on |
| `unreadableSymbol`, `symbolColor` | `doc.questionmark`, secondary |
| `showsProgressWhileLoading` | off (a spinner in a small thumbnail reads as broken); on in `PageBundleView` |
| `fadeDuration` | 0.25 s |

The blank sheet is public as `PaperPageSheet(style:)`, for a launch screen or a loading page that should look like
the thumbnails. It fills the frame it is given (`PaperPageSheet.pageAspectRatio` is a page's shape, 0.75); set
`showsStaffLines` off in its style to put your own marks on it. `.paperSheetEdge(cornerRadius:shadowRadius:)` gives
any view a sheet's rounded corners, hairline edge and hint of shadow, without which the light paper all but vanishes
on a light background.

#### Device Rotation Modifier

In apps that are locked to a specific orientation (e.g., portrait), you may still want certain UI elements to rotate to match the physical orientation of the device, just like the native iOS Camera app. You can achieve this with the `.rotatesWithDevice()` modifier.

**Usage**

This modifier requires an instance of the `OrientationManager` from the core ASimpleCameraKit library and supports two rotation styles:
- `.discrete` (default) - Rotates in 90-degree steps
- `.continuous` - Rotates smoothly with device movement

```swift
import SwiftUI
import ASimpleCameraKit
import ASimpleCameraKitUI

struct MyCameraView: View {
    // Get the orientation manager from your camera service
    @StateObject private var cameraService = CameraService()

    var body: some View {
        ZStack {
            // Your main, non-rotating content here...
            CameraPreviewView(session: cameraService.captureSession)
                .ignoresSafeArea()
            
            VStack {
                Spacer()
                
                // These buttons will rotate with the device
                HStack {
                    Button("Flash") { /* toggle flash */ }
                    Button("Grid") { /* toggle grid */ }
                    Button("Timer") { /* set timer */ }
                }
                .padding()
                .background(.thinMaterial)
                .cornerRadius(8)
                .rotatesWithDevice(
                    orientationManager: cameraService.orientationManager,
                    style: .discrete // or .continuous for smooth rotation
                )
                
                Spacer()
            }
        }
        .task {
            do {
                try await cameraService.prepareSession()
                await cameraService.startSession()
            } catch {
                // Handle setup errors
            }
        }
    }
}
```

#### LoadingOverlay

A customizable loading spinner component for displaying processing states.

```swift
struct ProcessingView: View {
    @State private var isProcessing = false
    
    var body: some View {
        ZStack {
            // Your main content
            
            if isProcessing {
                LoadingOverlay(
                    message: "Processing photo...",
                    backgroundOpacity: 0.7
                )
            }
        }
    }
}
```

## Advanced Usage

### Custom Error Handling

```swift
struct CameraViewWithCustomErrors: View {
    @StateObject private var cameraService = CameraService()
    @State private var errorMessage: String?
    @State private var showingError = false
    
    var body: some View {
        // ... camera UI
        .onReceive(cameraService.error) { error in
            if let error = error {
                errorMessage = error.localizedDescription
                showingError = true
            }
        }
        .alert("Camera Error", isPresented: $showingError) {
            Button("OK") { }
            Button("Retry") {
                Task {
                    try? await cameraService.prepareSession()
                    await cameraService.startSession()
                }
            }
        } message: {
            Text(errorMessage ?? "Unknown error")
        }
    }
}
```

### Orientation Monitoring

```swift
struct OrientationAwareView: View {
    @StateObject private var cameraService = CameraService()
    @State private var currentOrientation: UIDeviceOrientation = .portrait
    
    var body: some View {
        VStack {
            Text("Current orientation: \(currentOrientation.name)")
            
            // Your camera interface
        }
        .onReceive(cameraService.orientationManager.$currentOrientation) { orientation in
            currentOrientation = orientation
        }
    }
}
```

### Session Lifecycle Management

```swift
struct CameraLifecycleView: View {
    @StateObject private var cameraService = CameraService()
    @State private var isSessionRunning = false
    
    var body: some View {
        VStack {
            if isSessionRunning {
                Text("Camera is running")
                    .foregroundColor(.green)
            } else {
                Text("Camera is stopped")
                    .foregroundColor(.red)
            }
            
            Button(isSessionRunning ? "Stop Camera" : "Start Camera") {
                Task {
                    if isSessionRunning {
                        await cameraService.stopSession()
                    } else {
                        do {
                            try await cameraService.prepareSession()
                            await cameraService.startSession()
                        } catch {
                            // Handle errors
                        }
                    }
                }
            }
        }
        .onReceive(cameraService.isSessionRunning) { running in
            isSessionRunning = running
        }
    }
}
```

## API Reference

### CameraService

The main service class that manages camera operations.

#### Properties

- `captureSession: AVCaptureSession` - The active capture session
- `capturedImage: CurrentValueSubject<UIImage?, Never>` - Publisher for captured images
- `deviceOrientation: CurrentValueSubject<UIDeviceOrientation, Never>` - Publisher for device orientation
- `isSessionRunning: CurrentValueSubject<Bool, Never>` - Publisher for session state
- `error: CurrentValueSubject<Error?, Never>` - Publisher for errors
- `orientationManager: OrientationManager` - Orientation tracking manager

#### Methods

- `checkPermissions() async -> Bool` - Check camera permissions
- `prepareSession() async throws` - Setup camera session with permission checking; throws `.cameraUnavailable` without asking permission on a device with no back camera (the simulator)
- `startSession() async` - Start the camera session
- `stopSession() async` - Stop the camera session
- `capturePhoto() async throws` - Capture a photo and publish it on `capturedImage`
- `capturePhotoData() async throws -> Data` - Capture a photo and return its file data (HEIC or JPEG)
- `clearCapturedImage()` - Clear the captured image
- `getCurrentOrientation() -> UIDeviceOrientation` - Get current orientation

### OrientationManager

Manages device orientation using Core Motion for accuracy.

#### Properties

- `currentOrientation: UIDeviceOrientation` - Current device orientation
- `lastValidOrientation: UIDeviceOrientation` - Last valid capture orientation
- `continuousAngleRadians: Double` - Continuous rotation angle in radians for smooth animations
- `captureOrientation: UIDeviceOrientation` - Orientation to use for photo capture
- `videoOrientation: AVCaptureVideoOrientation` - Video orientation for AVFoundation

#### Methods

- `startTracking()` - Start orientation tracking (called automatically)
- `stopTracking()` - Stop orientation tracking

### CameraError

Enumeration of possible camera errors.

- `.cameraUnavailable` - Camera hardware is not available
- `.cannotAddInput` - Cannot add camera input to session
- `.cannotAddOutput` - Cannot add photo output to session
- `.photoCaptureFailed` - Photo capture operation failed
- `.unknownError` - An unknown error occurred
- `.accessDenied` - Camera access permission denied

## Best Practices

1. **Use prepareSession()** before starting the camera session - it handles permissions and setup
2. **Handle errors gracefully** using the provided error types and alert modifier
3. **Use orientation manager** from camera service for consistent orientation handling
4. **Stop sessions** when the camera view disappears to save battery
5. **Clear captured images** when no longer needed to free memory

## 🤝 Contributing

1. **Fork the repository**
2. **Create a feature branch**: `git checkout -b feature/amazing-feature`
3. **Run tests**: `tests/`
5. **Commit changes**: `git commit -m 'Add amazing feature'`
6. **Push to branch**: `git push origin feature/amazing-feature`
7. **Open a Pull Request**

## 📄 License

MIT License - see [LICENSE](LICENSE) file for details.

## 🆘 Support

- **Documentation**: Check the inline code documentation
- **Issues**: Open GitHub issues for bugs and feature requests
- **Discussions**: Use GitHub Discussions for questions and ideas