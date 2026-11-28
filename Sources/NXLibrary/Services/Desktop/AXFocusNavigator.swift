import ApplicationServices
import AppKit
import NXLibraryCore

/// The left stick's focus in an app: the controls of its front window (buttons, links, fields…) read through
/// Accessibility, and `SpatialFocus` to pick the next one. The focus is Arcane's own ring; pressing it uses the
/// element's press action, or a click at its centre for elements without one.
@MainActor
final class AXFocusNavigator {
    /// The focused control's frame in AX coordinates; nil when nothing is focused.
    private(set) var focusFrame: CGRect?
    var onChange: ((CGRect?) -> Void)?
    /// Nothing lies further that way in view: the session scrolls, then calls `continueAfterScroll`.
    var onEdge: ((MoveDirection, CGRect) -> Void)?
    /// The window has no control Accessibility can reach (a canvas, some Electron apps): only a pointer works.
    var onNothingToFocus: (() -> Void)?

    private var pid: pid_t?
    private var candidates: [(candidate: FocusCandidate, element: AXElement)] = []
    /// The first `pageCount` candidates are inside a page (a browser's web area).
    private var pageCount = 0
    private var current: (candidate: FocusCandidate, element: AXElement)?
    private var stale = true
    private var reading = false
    private var pendingMove: MoveDirection??

    /// The most elements read from one window; the walk stops there (a long web page).
    nonisolated static let elementLimit = 2500
    nonisolated static let timeBudget: TimeInterval = 0.6

    func attach(_ pid: pid_t?) {
        guard pid != self.pid else { return }
        self.pid = pid
        clear()
    }

    /// The window changed under the focus (scroll, navigation, new window): read it again on the next move.
    func invalidate() { stale = true }

    func clear() {
        candidates = []
        current = nil
        stale = true
        publish(nil)
    }

    /// Moves the focus; the first move after a change reads the window first and starts from its top left.
    func move(_ direction: MoveDirection) {
        if stale || candidates.isEmpty {
            refresh(then: direction)
            return
        }
        step(direction)
    }

    private func step(_ direction: MoveDirection?) {
        guard !candidates.isEmpty else { return publish(nil) }
        let all = candidates.map(\.candidate)
        let next: FocusCandidate?
        if let current, let direction {
            next = SpatialFocus.next(from: current.candidate.frame, direction: direction, among: all)
            if next == nil { onEdge?(direction, current.candidate.frame) }
        } else {
            // Start in the page when there is one (a browser), else in the window.
            let start = pageCount > 0 ? Array(all.prefix(pageCount)) : all
            let viewport = start.reduce(CGRect.null) { $0.union($1.frame) }
            next = SpatialFocus.initial(among: start, in: viewport)
        }
        guard let next, let found = candidates.first(where: { $0.candidate.id == next.id }) else { return }
        current = found
        publish(found.candidate.frame)
    }

    /// After a scroll past the edge: reads the window again and moves on from `frame` (where the focused control
    /// went); with nothing further, the focus stays on that control.
    func continueAfterScroll(from frame: CGRect, direction: MoveDirection) {
        guard let pid, !reading else { return }
        reading = true
        DesktopAX.queue.async { [weak self] in
            let found = Self.read(pid: pid)
            Task { @MainActor in
                guard let self, self.pid == pid else { return }
                self.reading = false
                self.stale = false
                self.candidates = found.candidates
                self.pageCount = found.pageCount
                let all = found.candidates.map(\.candidate)
                let target = SpatialFocus.next(from: frame, direction: direction, among: all)
                    ?? all.min { Self.distance($0.frame, frame) < Self.distance($1.frame, frame) }
                guard let target, let entry = found.candidates.first(where: { $0.candidate.id == target.id }) else {
                    return self.publish(nil)
                }
                self.current = entry
                self.publish(entry.candidate.frame)
            }
        }
    }

    private static func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        hypot(a.midX - b.midX, a.midY - b.midY)
    }

    private func refresh(then direction: MoveDirection?) {
        guard let pid else { return }
        if reading {
            pendingMove = .some(direction)
            return
        }
        reading = true
        let previous = current?.candidate.frame
        DesktopAX.queue.async { [weak self] in
            let found = Self.read(pid: pid)
            Task { @MainActor in
                guard let self, self.pid == pid else { return }
                self.reading = false
                self.stale = false
                self.candidates = found.candidates
                self.pageCount = found.pageCount
                if found.candidates.isEmpty { self.onNothingToFocus?() }
                // Keep the focus on the same spot when it is still there (a re-read after scrolling).
                self.current = previous.flatMap { frame in found.candidates.first { $0.candidate.frame == frame } }
                self.step(self.current == nil ? nil : direction)
                if let pending = self.pendingMove {
                    self.pendingMove = nil
                    if let pending { self.move(pending) }
                }
            }
        }
    }

    /// Presses the focused control. Text fields take the keyboard focus instead (the watcher then opens the
    /// on-screen keyboard). Returns the point to click when the element has no action of its own.
    func activate(poster: SystemEventPoster, mainHeight: CGFloat) {
        guard let current else { return }
        let element = current.element
        let frame = current.candidate.frame
        DesktopAX.queue.async { [weak self] in
            let role = element.role
            let pressed: Bool
            if AXRoles.isTextInput(role: role, subrole: element.subrole) {
                pressed = element.set(kAXFocusedAttribute, kCFBooleanTrue)
            } else if element.actions.contains(kAXPressAction) {
                pressed = element.perform(kAXPressAction)
            } else {
                pressed = false
            }
            Task { @MainActor [weak self] in
                if !pressed { poster.click(at: CGPoint(x: frame.midX, y: frame.midY)) }
                self?.invalidate()
            }
        }
    }

    /// The focused control's context menu: its own Show Menu action, else a right click at its centre.
    func showMenu(poster: SystemEventPoster) {
        guard let current else { return }
        let element = current.element
        let frame = current.candidate.frame
        DesktopAX.queue.async {
            let shown = element.actions.contains(kAXShowMenuAction) && element.perform(kAXShowMenuAction)
            Task { @MainActor in
                if !shown { poster.click(at: CGPoint(x: frame.midX, y: frame.midY), button: .right) }
            }
        }
    }

    private func publish(_ frame: CGRect?) {
        focusFrame = frame
        onChange?(frame)
    }

    /// Reads the front window's controls. A page (a browser's `AXWebArea`) can hold thousands of elements while
    /// the window's own toolbar holds a few dozen, so the window is read first without its pages, then the pages
    /// with the rest of the budget; the focus starts in the page. Runs on `DesktopAX.queue`.
    nonisolated private static func read(pid: pid_t)
        -> (candidates: [(candidate: FocusCandidate, element: AXElement)], pageCount: Int) {
        let app = AXElement.application(pid)
        guard let window = DesktopAX.frontWindow(of: app), let windowFrame = window.frame else { return ([], 0) }
        let deadline = Date().addingTimeInterval(timeBudget)
        var walk = Walk(windowFrame: windowFrame)
        var pages: [AXElement] = []
        walk.visit([window], limit: chromeLimit, deadline: deadline, pages: &pages)
        var none: [AXElement] = []
        walk.inPage = true
        for page in pages { walk.visit([page], limit: elementLimit, deadline: deadline, pages: &none) }
        // Page controls first: `step(nil)` starts from the first candidates when the page has any.
        let page = walk.found.filter(\.inPage)
        let ordered = page + walk.found.filter { !$0.inPage }
        return (ordered.enumerated().map { index, entry in
            (FocusCandidate(id: index, frame: entry.frame), entry.element)
        }, page.count)
    }

    /// The window's own controls (toolbar, sidebar…) read before its pages.
    nonisolated static let chromeLimit = 600

    private struct Walk {
        let windowFrame: CGRect
        var inPage = false
        var found: [(frame: CGRect, element: AXElement, inPage: Bool)] = []
        var seenFrames = Set<String>()

        /// Breadth first from `roots`, keeping navigable controls in view. With `pages` given, page areas are set
        /// aside there instead of entered.
        mutating func visit(_ roots: [AXElement], limit: Int, deadline: Date, pages: inout [AXElement]) {
            var queue = roots
            var index = 0
            while index < queue.count, index < limit, Date() < deadline {
                let element = queue[index]
                index += 1
                let role = element.role
                if role == "AXWebArea", !inPage {
                    pages.append(element)
                    continue
                }
                if let frame = element.frame, !roots.contains(element) {
                    let pressable = role == "AXGroup" || role == "AXImage" || role == "AXStaticText" || role == "AXCell"
                        ? element.actions.contains(kAXPressAction) : false
                    if AXRoles.isNavigable(role: role, subrole: element.subrole, pressable: pressable, frame: frame,
                                           window: windowFrame) {
                        let visible = frame.intersection(windowFrame)
                        // One stop per spot: a link and the text inside it share a frame.
                        if seenFrames.insert("\(Int(visible.minX)),\(Int(visible.minY)),\(Int(visible.width))").inserted {
                            found.append((visible, element, inPage))
                        }
                        // A control's insides are not stops of their own, except rows (cells, buttons in a row).
                        if role != "AXRow" { continue }
                    }
                    // Off-window containers hold nothing visible.
                    if !frame.intersects(windowFrame) { continue }
                }
                queue.append(contentsOf: element.children)
            }
        }
    }
}
