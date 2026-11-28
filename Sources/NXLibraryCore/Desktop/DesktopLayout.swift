import CoreGraphics

/// How two apps share the app area.
public enum SplitOrientation: String, Codable, CaseIterable, Sendable {
    /// Side by side.
    case horizontal
    /// One above the other.
    case vertical

    public var toggled: SplitOrientation { self == .horizontal ? .vertical : .horizontal }
}

/// Where TV mode puts app windows. Rectangles are in AppKit screen coordinates (origin at the bottom left of the
/// main screen, y up) unless the name says AX: Accessibility places windows in global coordinates with the origin
/// at the top left of the main screen, y down.
public enum DesktopLayout {
    /// An app takes the whole screen but the strip of the menu bar (SwiftDeck's status bar covers it) and the
    /// Dock when it does not hide.
    public static let appFraction: CGFloat = 1
    /// The corners the frame draws over a window's rounded ones, so the app looks square to the screen's edges.
    public static let cornerCover: CGFloat = 26
    /// The gap between two panes of a split.
    public static let splitGap: CGFloat = 12
    /// A plain title bar is at most this tall; a taller strip is a toolbar with controls and stays visible.
    public static let maxPlainTitleBar: CGFloat = 40

    /// The app area: `fraction` of `screen`, centred, then kept inside `visible` (what the menu bar and the Dock
    /// leave), so neither ever sits over the app.
    public static func appArea(screen: CGRect, visible: CGRect, fraction: CGFloat = appFraction) -> CGRect {
        let width = min(screen.width * fraction, visible.width)
        let height = min(screen.height * fraction, visible.height)
        let x = clamp(screen.midX - width / 2, visible.minX, visible.maxX - width)
        let y = clamp(screen.midY - height / 2, visible.minY, visible.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height).integral
    }

    /// One pane fills the area; two split it in halves with `splitGap` between them. The first pane is the left
    /// one (horizontal) or the top one (vertical).
    public static func panes(in area: CGRect, count: Int, orientation: SplitOrientation,
                             gap: CGFloat = splitGap) -> [CGRect] {
        guard count > 1 else { return [area] }
        switch orientation {
        case .horizontal:
            let width = (area.width - gap) / 2
            return [CGRect(x: area.minX, y: area.minY, width: width, height: area.height),
                    CGRect(x: area.maxX - width, y: area.minY, width: width, height: area.height)].map(\.integral)
        case .vertical:
            // AppKit's y grows upwards: the top pane has the higher origin.
            let height = (area.height - gap) / 2
            return [CGRect(x: area.minX, y: area.maxY - height, width: area.width, height: height),
                    CGRect(x: area.minX, y: area.minY, width: area.width, height: height)].map(\.integral)
        }
    }

    /// AppKit rectangle → AX rectangle. `mainHeight` is the height of the main screen (the one at the origin).
    public static func axRect(fromAppKit rect: CGRect, mainHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// A global AppKit rectangle in a view that covers `screen`: from the screen's top left, y down. The screen may
    /// sit anywhere in the global space (a television beside or above the Mac's display).
    public static func local(_ rect: CGRect, in screen: CGRect) -> CGRect {
        CGRect(x: rect.minX - screen.minX, y: screen.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    /// AX rectangle → AppKit rectangle.
    public static func appKitRect(fromAX rect: CGRect, mainHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Whether a pane (AppKit) starts at the top of the app area, right under SwiftDeck's status bar: only there can
    /// a window's title bar ride above it. The lower pane of a stacked split would push its bar into the upper one.
    public static func tucksTitleBar(pane: CGRect, area: CGRect) -> Bool {
        pane.maxY >= area.maxY - 1
    }

    /// A window frame (AX) whose plain title bar of `titleBar` points rides above the pane, under the shell's top
    /// margin, so the pane shows only the window's content: the "borderless" look. Nil when `titleBar` is not a
    /// plain title bar. Only for a pane that `tucksTitleBar`.
    public static func concealingTitleBar(pane axPane: CGRect, titleBar: CGFloat) -> CGRect? {
        guard titleBar > 0, titleBar <= maxPlainTitleBar else { return nil }
        return CGRect(x: axPane.minX, y: axPane.minY - titleBar, width: axPane.width, height: axPane.height + titleBar)
    }

    /// The title bar's height from the close button's frame (AX): the button sits centred in the bar.
    public static func titleBarHeight(window axWindow: CGRect, closeButton: CGRect) -> CGFloat {
        max(0, (closeButton.midY - axWindow.minY) * 2).rounded()
    }

    /// A window that cannot be resized keeps its size and is centred in its pane, kept inside it when larger.
    public static func centred(size: CGSize, in pane: CGRect) -> CGRect {
        CGRect(x: max(pane.minX, pane.midX - size.width / 2), y: max(pane.minY, pane.midY - size.height / 2),
               width: size.width, height: size.height).integral
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        high < low ? low : min(max(value, low), high)
    }
}
