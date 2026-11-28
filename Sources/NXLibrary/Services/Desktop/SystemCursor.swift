import AppKit
import CoreGraphics

/// Hides macOS's own pointer while the controller drives an app: SwiftDeck draws its large pointer instead.
/// macOS hides the pointer only for the app in front, so SwiftDeck first asks the window server to let it hide
/// the pointer from the background ("SetsCursorInBackground", a private window-server property that pointer
/// utilities use). Looked up at run time: if a macOS version drops it, hiding works only while SwiftDeck is in
/// front and nothing else changes. Moving a real mouse shows the pointer again.
@MainActor
enum SystemCursor {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    private static var hidden = false

    /// Asked once: may this app hide the pointer while another app is in front.
    private static let background: Bool = {
        let everywhere = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let connection = dlsym(everywhere, "_CGSDefaultConnection") ?? dlsym(everywhere, "CGSMainConnectionID"),
              let property = dlsym(everywhere, "CGSSetConnectionProperty") else { return false }
        let id = unsafeBitCast(connection, to: Connection.self)()
        return unsafeBitCast(property, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString,
                                                             kCFBooleanTrue) == 0
    }()

    static func hide() {
        guard !hidden else { return }
        _ = background
        CGDisplayHideCursor(CGMainDisplayID())
        hidden = true
    }

    static func show() {
        guard hidden else { return }
        CGDisplayShowCursor(CGMainDisplayID())
        hidden = false
    }

    /// Hides the pointer again where macOS may have shown it by itself while SwiftDeck held it hidden (another
    /// app or Space came forward, a menu opened): a show and a hide, so SwiftDeck's count stays at one. Called on
    /// those moments only, never per frame.
    static func reassert() {
        guard hidden else { return }
        CGDisplayShowCursor(CGMainDisplayID())
        CGDisplayHideCursor(CGMainDisplayID())
    }
}
