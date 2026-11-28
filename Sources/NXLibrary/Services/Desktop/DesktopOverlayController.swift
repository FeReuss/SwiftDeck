import AppKit
import Combine
import NXLibraryCore
import SwiftUI

/// The windows TV mode draws over other apps, as the launch cover (`LaunchCoverPanel`): borderless, never
/// activated, over the Dock and the menu bar, on every Space (full-screen games included), and transparent to the
/// mouse, so the app under them keeps its keyboard focus and every click.
/// - the frame: the status bar over the menu bar's strip, the window corners, the button hints, the focus ring,
///   the strips, the keyboard and the search; over a game, only the quick menu;
/// - the pointer: a small window with SwiftDeck's large pointer, moved as the pointer moves, so the frame is not
///   redrawn 120 times a second;
/// - the shield: an empty window on the game's Space that takes the key while the quick menu is over a game, so
///   SwiftDeck is the active app and the game, which reads the controller only while active, ignores it.
/// Over SwiftDeck's own dialog (a file picker) only the frame's hints show.
@MainActor
final class DesktopOverlayController {
    private var frame: DesktopOverlayPanel?
    private var pointer: DesktopOverlayPanel?
    private var shield: GameShieldPanel?
    private var watch: AnyCancellable?
    private weak var session: DesktopSession?

    static let pointerSize: CGFloat = 64

    func start(session: DesktopSession, root: @escaping () -> AnyView) {
        self.session = session
        session.onPointer = { [weak self] point in self?.movePointer(to: point) }
        session.onHoldGame = { [weak self] held in held ? self?.holdGame() : self?.releaseGame() }
        watch = session.$isAppInFront.combineLatest(session.$isGameInFront, session.$isEnabled, session.$layer)
            .combineLatest(session.$dialog.map { $0 != nil })
            .map { state, dialog in
                let (inFront, game, enabled, layer) = state
                return enabled && (inFront ? !game || layer == .quickMenu : dialog)
            }
            .removeDuplicates()
            .sink { [weak self] visible in visible ? self?.showFrame(root()) : self?.hideFrame() }
    }

    private func showFrame(_ content: AnyView) {
        guard let screen = DesktopSession.tvScreen() else { return }
        let panel = frame ?? DesktopOverlayPanel(frame: screen.frame)
        if frame == nil {
            panel.contentView = NSHostingView(rootView: content)
            frame = panel
        }
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
    }

    private func hideFrame() {
        frame?.orderOut(nil)
        movePointer(to: nil)
    }

    /// SwiftDeck becomes the active app without leaving the game's Space: the shield, on every Space, is made key
    /// before the activation, so macOS has no window elsewhere to switch to.
    private func holdGame() {
        guard let screen = DesktopSession.tvScreen() else { return }
        let panel = shield ?? GameShieldPanel(frame: screen.frame)
        shield = panel
        panel.setFrame(screen.frame, display: false)
        panel.orderFrontRegardless()
        panel.makeKey()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func releaseGame() {
        shield?.orderOut(nil)
    }

    /// Moves the large pointer so its tip is at a Quartz point (y down), or hides it.
    private func movePointer(to point: CGPoint?) {
        guard let point, frame?.isVisible == true, session?.isGameInFront == false,
              let screen = NSScreen.screens.first else {
            pointer?.orderOut(nil)
            return
        }
        let size = Self.pointerSize
        let panel = pointer ?? {
            let panel = DesktopOverlayPanel(frame: CGRect(x: 0, y: 0, width: size, height: size))
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            panel.contentView = NSHostingView(rootView: LargePointerView())
            pointer = panel
            return panel
        }()
        // The tip sits at the panel's top-left corner, where `LargePointerView` draws it.
        let appKitY = screen.frame.height - point.y
        panel.setFrameOrigin(CGPoint(x: point.x - LargePointerView.tip.x, y: appKitY - size + LargePointerView.tip.y))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

final class DesktopOverlayPanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // Over the Dock and the menu bar; context menus and alerts of the app still open above it.
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The shield over a game: clear, under the frame, transparent to the mouse, but able to be the key window.
final class GameShieldPanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// SwiftDeck's pointer: a large arrow, white with a dark outline and the theme's glow, readable from the couch.
/// macOS's own pointer hides while it shows (`SystemCursor`).
struct LargePointerView: View {
    /// Where the arrow's tip is in the view.
    static let tip = CGPoint(x: 6, y: 4)

    var body: some View {
        ZStack(alignment: .topLeading) {
            ArrowShape()
                .fill(.white)
                .overlay(ArrowShape().stroke(.black.opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round)))
                .shadow(color: SeleneTheme.focusGlowStrong, radius: 8)
                .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                .frame(width: 34, height: 48)
                .offset(x: Self.tip.x, y: Self.tip.y)
        }
        .frame(width: DesktopOverlayController.pointerSize, height: DesktopOverlayController.pointerSize,
               alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// The classic pointer arrow, tip at the top left of its frame.
    struct ArrowShape: Shape {
        func path(in rect: CGRect) -> Path {
            let w = rect.width, h = rect.height
            var path = Path()
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 0, y: h * 0.78))
            path.addLine(to: CGPoint(x: w * 0.27, y: h * 0.6))
            path.addLine(to: CGPoint(x: w * 0.47, y: h))
            path.addLine(to: CGPoint(x: w * 0.66, y: h * 0.92))
            path.addLine(to: CGPoint(x: w * 0.47, y: h * 0.53))
            path.addLine(to: CGPoint(x: w, y: h * 0.53))
            path.closeSubpath()
            return path
        }
    }
}
