import UIKit

/// Everything `CaptureCameraViewController` draws: colours, fonts, icons and sizes. Looks only; what the screen does
/// (the camera session, portrait lock, rotation, focus, capture) isn't styled. Apps add their own controls through
/// accessory slots, not here.
///
/// The defaults are ContactCapture's camera screen, where this screen came from. Change only what you need; set a
/// new style on the controller at any time and it is applied at once.
///
/// ```swift
/// var style = CaptureCameraStyle()
/// style.guidance.text = "Fill the frame with the card"
/// style.shutter.fillColor = .systemYellow
/// style.shutter.icon = .image(UIImage(named: "Shutter")!)
/// style.focusIndicator.color = .systemTeal
/// ```
public struct CaptureCameraStyle {
    /// Behind the live picture, and all there is before it starts or without a camera.
    public var backgroundColor: UIColor
    /// The view's `tintColor`, inherited by UIKit accessories. Nil keeps the app's.
    public var tintColor: UIColor?
    public var cancelButton: CancelButton
    public var shutter: Shutter
    public var guidance: Guidance
    public var focusIndicator: FocusIndicator
    /// The spinner shown while a photo is taken.
    public var spinnerColor: UIColor

    public init(backgroundColor: UIColor = .black,
                tintColor: UIColor? = nil,
                cancelButton: CancelButton = CancelButton(),
                shutter: Shutter = Shutter(),
                guidance: Guidance = Guidance(),
                focusIndicator: FocusIndicator = FocusIndicator(),
                spinnerColor: UIColor = .white) {
        self.backgroundColor = backgroundColor
        self.tintColor = tintColor
        self.cancelButton = cancelButton
        self.shutter = shutter
        self.guidance = guidance
        self.focusIndicator = focusIndicator
        self.spinnerColor = spinnerColor
    }

    /// An SF Symbol, or an app's own image.
    public enum Icon {
        case symbol(String, pointSize: CGFloat, weight: UIImage.SymbolWeight = .medium)
        case image(UIImage)

        var image: UIImage? {
            switch self {
            case .symbol(let name, let pointSize, let weight):
                UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight))
            case .image(let image):
                image
            }
        }
    }

    /// At the top right. It closes nothing itself; the delegate decides.
    public struct CancelButton {
        public var icon: Icon
        public var color: UIColor
        public var backgroundColor: UIColor
        public var accessibilityLabel: String

        public init(icon: Icon = .symbol("xmark", pointSize: 20),
                    color: UIColor = .white,
                    backgroundColor: UIColor = .clear,
                    accessibilityLabel: String = "Cancel") {
            self.icon = icon
            self.color = color
            self.backgroundColor = backgroundColor
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// The round capture button.
    public struct Shutter {
        public var diameter: CGFloat
        public var fillColor: UIColor
        public var borderColor: UIColor
        public var borderWidth: CGFloat
        /// Drawn in the middle; nil for a plain disc.
        public var icon: Icon?
        public var iconColor: UIColor
        public var accessibilityLabel: String

        public init(diameter: CGFloat = 70,
                    fillColor: UIColor = .white,
                    borderColor: UIColor = .white,
                    borderWidth: CGFloat = 4,
                    icon: Icon? = .symbol("camera.fill", pointSize: 28),
                    iconColor: UIColor = .black,
                    accessibilityLabel: String = "Take photo") {
            self.diameter = diameter
            self.fillColor = fillColor
            self.borderColor = borderColor
            self.borderWidth = borderWidth
            self.icon = icon
            self.iconColor = iconColor
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// The caption above the shutter.
    public struct Guidance {
        /// Nil hides the caption and its backing.
        public var text: String?
        public var font: UIFont
        public var textColor: UIColor
        public var backgroundColor: UIColor
        public var cornerRadius: CGFloat

        public init(text: String? = nil,
                    font: UIFont = .systemFont(ofSize: 17),
                    textColor: UIColor = .white,
                    backgroundColor: UIColor = UIColor.black.withAlphaComponent(0.5),
                    cornerRadius: CGFloat = 10) {
            self.text = text
            self.font = font
            self.textColor = textColor
            self.backgroundColor = backgroundColor
            self.cornerRadius = cornerRadius
        }
    }

    /// The corner brackets that show where a tap focused.
    public struct FocusIndicator {
        public var color: UIColor
        /// The side of the square the brackets mark.
        public var size: CGFloat
        /// How far each bracket runs along its two sides.
        public var cornerLength: CGFloat
        public var lineWidth: CGFloat

        public init(color: UIColor = .systemYellow, size: CGFloat = 70, cornerLength: CGFloat = 15, lineWidth: CGFloat = 1.5) {
            self.color = color
            self.size = size
            self.cornerLength = cornerLength
            self.lineWidth = lineWidth
        }
    }
}
