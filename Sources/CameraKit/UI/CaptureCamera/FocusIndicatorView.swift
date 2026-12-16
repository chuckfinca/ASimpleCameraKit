import UIKit

/// Corner brackets (yellow by default) that appear where the preview was tapped to focus, then fade.
final class FocusIndicatorView: UIView {
    private let corners = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isHidden = true
        isUserInteractionEnabled = false
        corners.fillColor = UIColor.clear.cgColor
        layer.addSublayer(corners)
        apply(CaptureCameraStyle.FocusIndicator())
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func apply(_ style: CaptureCameraStyle.FocusIndicator) {
        bounds = CGRect(x: 0, y: 0, width: style.size, height: style.size)
        corners.path = Self.cornerPath(in: bounds, length: style.cornerLength).cgPath
        corners.strokeColor = style.color.cgColor
        corners.lineWidth = style.lineWidth
    }

    /// Springs in from 1.3 times its size, holds, then fades out.
    func show(at point: CGPoint) {
        center = point
        transform = CGAffineTransform(scaleX: 1.3, y: 1.3)
        alpha = 1
        isHidden = false

        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseInOut) {
            self.transform = .identity
        } completion: { _ in
            UIView.animate(withDuration: 0.4, delay: 0.6, options: .curveEaseOut) {
                self.alpha = 0
            } completion: { _ in
                self.isHidden = true
            }
        }
    }

    private static func cornerPath(in rect: CGRect, length: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()

        path.move(to: CGPoint(x: 0, y: length))
        path.addLine(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: length, y: 0))

        path.move(to: CGPoint(x: rect.maxX - length, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: length))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY))

        path.move(to: CGPoint(x: length, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.maxY - length))
        return path
    }
}
