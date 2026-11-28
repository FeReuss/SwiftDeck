import ApplicationServices
import AppKit

/// A thin, value-typed view of an Accessibility element of another app. Every call is a blocking message to
/// that app: TV mode makes them off the main thread (`DesktopAX.queue`) with a short timeout, so a busy app
/// never stalls Arcane's interface.
struct AXElement: Hashable, @unchecked Sendable {
    let ref: AXUIElement

    static func application(_ pid: pid_t) -> AXElement {
        let element = AXElement(ref: AXUIElementCreateApplication(pid))
        AXUIElementSetMessagingTimeout(element.ref, DesktopAX.timeout)
        return element
    }

    static func == (lhs: AXElement, rhs: AXElement) -> Bool { CFEqual(lhs.ref, rhs.ref) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(ref)) }

    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ref, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func string(_ attribute: String) -> String? { value(attribute) as? String }
    func bool(_ attribute: String) -> Bool? { (value(attribute) as? NSNumber)?.boolValue }
    func int(_ attribute: String) -> Int? { (value(attribute) as? NSNumber)?.intValue }

    func element(_ attribute: String) -> AXElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXElement(ref: value as! AXUIElement)
    }

    func elements(_ attribute: String) -> [AXElement] {
        guard let array = value(attribute) as? [AnyObject] else { return [] }
        return array.compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? AXElement(ref: item as! AXUIElement) : nil
        }
    }

    var role: String? { string(kAXRoleAttribute) }
    var subrole: String? { string(kAXSubroleAttribute) }
    var title: String? { string(kAXTitleAttribute) }
    var children: [AXElement] { elements(kAXChildrenAttribute) }

    var actions: [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(ref, &names) == .success else { return [] }
        return (names as? [String]) ?? []
    }

    /// Position and size in AX coordinates (top-left origin, y down).
    var frame: CGRect? {
        guard let position = point(kAXPositionAttribute), let size = size(kAXSizeAttribute) else { return nil }
        return CGRect(origin: position, size: size)
    }

    private func point(_ attribute: String) -> CGPoint? {
        guard let value = value(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private func size(_ attribute: String) -> CGSize? {
        guard let value = value(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }

    func isSettable(_ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(ref, attribute as CFString, &settable) == .success && settable.boolValue
    }

    @discardableResult
    func set(_ attribute: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(ref, attribute as CFString, value) == .success
    }

    @discardableResult
    func setFrame(_ rect: CGRect) -> Bool {
        var origin = rect.origin
        var size = rect.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return false }
        // Size, position, then size again: a window kept inside the screen by its old size grows after the move.
        set(kAXSizeAttribute, extent)
        let moved = set(kAXPositionAttribute, position)
        set(kAXSizeAttribute, extent)
        return moved
    }

    @discardableResult
    func perform(_ action: String) -> Bool {
        AXUIElementPerformAction(ref, action as CFString) == .success
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(ref, &pid) == .success ? pid : nil
    }
}

enum DesktopAX {
    /// One serial queue for every message to other apps, so their order is kept.
    static let queue = DispatchQueue(label: "local.nxlibrary.desktop.ax", qos: .userInitiated)
    /// Seconds an app may take to answer before Arcane gives up on that call.
    static let timeout: Float = 0.3

    /// The focused window of an app, else its main window, else the first standard one.
    static func frontWindow(of app: AXElement) -> AXElement? {
        if let focused = app.element(kAXFocusedWindowAttribute) { return focused }
        if let main = app.element(kAXMainWindowAttribute) { return main }
        return app.elements(kAXWindowsAttribute).first { $0.subrole == kAXStandardWindowSubrole }
    }
}
