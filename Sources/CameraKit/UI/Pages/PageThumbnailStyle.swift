import SwiftUI

/// How a `PageThumbnail` looks before its image is read, and when it can't be. Looks only: every style reads the same
/// way. Set it for a whole screen with `.pageThumbnailStyle(_:)`; the kit's own screens take it from there too.
public struct PageThumbnailStyle: Sendable {
    /// The blank sheet shown in place of the page.
    public var paperColor: Color
    /// The faint staff lines across the sheet while the page is read.
    public var staffLineColor: Color
    public var showsStaffLines: Bool
    /// Over the sheet when the image can't be read, such as `doc.questionmark`.
    public var unreadableSymbol: String
    public var symbolColor: Color
    /// A spinner over the sheet while the page is read: for large pages, which take a moment; never for small ones,
    /// where a spinner reads as broken.
    public var showsProgressWhileLoading: Bool
    /// How long the image takes to fade in over the sheet.
    public var fadeDuration: Double

    public init(
        paperColor: Color = PageThumbnailStyle.standardPaper,
        staffLineColor: Color = Color.primary.opacity(0.12),
        showsStaffLines: Bool = true,
        unreadableSymbol: String = "doc.questionmark",
        symbolColor: Color = Color.secondary,
        showsProgressWhileLoading: Bool = false,
        fadeDuration: Double = 0.25
    ) {
        self.paperColor = paperColor
        self.staffLineColor = staffLineColor
        self.showsStaffLines = showsStaffLines
        self.unreadableSymbol = unreadableSymbol
        self.symbolColor = symbolColor
        self.showsProgressWhileLoading = showsProgressWhileLoading
        self.fadeDuration = fadeDuration
    }

    public static let standard = PageThumbnailStyle()

    /// Warm off-white in light mode; in dark mode a dim grey sheet, not a bright one glaring out of a dark list.
    public static let standardPaper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 0.2, alpha: 1)
                                           : UIColor(red: 0.988, green: 0.976, blue: 0.949, alpha: 1)
    })
}

private struct PageThumbnailStyleKey: EnvironmentKey {
    static let defaultValue = PageThumbnailStyle.standard
}

public extension EnvironmentValues {
    var pageThumbnailStyle: PageThumbnailStyle {
        get { self[PageThumbnailStyleKey.self] }
        set { self[PageThumbnailStyleKey.self] = newValue }
    }
}

public extension View {
    /// Skins every `PageThumbnail` inside.
    func pageThumbnailStyle(_ style: PageThumbnailStyle) -> some View {
        environment(\.pageThumbnailStyle, style)
    }
}
