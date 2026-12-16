import UIKit

/// Holds the interface in portrait while the camera screen is up, in an app that otherwise rotates.
///
/// Why this way: UIKit asks a view controller for its orientations only if it is the window's root or presented
/// full screen with UIKit. SwiftUI's `.fullScreenCover` presents its own hosting controller, which answers for the
/// whole app, so a controller inside it is never asked. The app delegate, though, is always asked; this lock is
/// what it answers. ContactCapture never met this because its iPhone app is portrait-only.
///
/// An app that rotates returns the lock from its delegate:
///
/// ```swift
/// final class AppDelegate: NSObject, UIApplicationDelegate {
///     func application(_ application: UIApplication,
///                      supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
///         InterfaceOrientationLock.supportedOrientations
///     }
/// }
/// ```
///
/// `CaptureCameraViewController` locks when it appears and unlocks when it has gone. A portrait-only app needs
/// nothing. On iPad an app taking part in multitasking (every orientation, no `UIRequiresFullScreen`) isn't locked;
/// the lock is for iPhone.
@MainActor
public enum InterfaceOrientationLock {
    /// What the app delegate should return: the app's own orientations (Info.plist) when nothing holds the lock.
    public private(set) static var supportedOrientations: UIInterfaceOrientationMask = .all

    /// How many screens hold the lock; one going away doesn't unlock another still up.
    private static var holders = 0

    static var isLocked: Bool { holders > 0 }

    /// Turns the interface to portrait and keeps it there until every `lockToPortrait` has its `unlock`.
    static func lockToPortrait() {
        holders += 1
        supportedOrientations = .portrait
        updateWindows(requesting: .portrait)
    }

    static func unlock() {
        guard holders > 0 else { return }
        holders -= 1
        guard holders == 0 else { return }
        supportedOrientations = .all
        updateWindows(requesting: nil)
    }

    /// iOS 16 doesn't turn the interface when the answer changes until it is told the answer changed; a scene
    /// asked for portrait turns at once instead of on the next movement of the device.
    private static func updateWindows(requesting orientations: UIInterfaceOrientationMask?) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                var controller = window.rootViewController
                while let current = controller {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = current.presentedViewController
                }
            }
            if let orientations {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations))
            }
        }
    }
}
