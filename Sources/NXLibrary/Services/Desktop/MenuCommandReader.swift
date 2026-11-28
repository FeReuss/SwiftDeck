import ApplicationServices
import AppKit
import NXLibraryCore

/// The commands of the app in front, read from its menu bar through Accessibility. TV mode covers the menu
/// bar, so the in-app search and the edit wheel reach the menus here: pressing an item runs it as a click would,
/// whatever the keyboard layout.
@MainActor
final class MenuCommandReader {
    private(set) var commands: [AppCommand] = []
    private var items: [Int: (element: AXElement, character: String?, modifiers: Int)] = [:]
    private var pid: pid_t?
    private var generation = 0

    nonisolated static let itemLimit = 800
    /// A big app's menus can take seconds to read; the search shows what was read by then.
    nonisolated static let timeBudget: TimeInterval = 1.2

    /// The app the reader works on, without reading its menus yet: they are read when the search opens.
    func attach(pid: pid_t) {
        guard pid != self.pid else { return }
        self.pid = pid
        generation += 1
        commands = []
        items = [:]
    }

    /// Reads the app's menus (skipping the Apple menu); `completion` runs on the main actor with the commands.
    func load(pid: pid_t, completion: (@MainActor ([AppCommand]) -> Void)? = nil) {
        self.pid = pid
        generation += 1
        let ticket = generation
        DesktopAX.queue.async { [weak self] in
            let read = Self.read(pid: pid)
            Task { @MainActor in
                guard let self, self.generation == ticket else { return }
                self.commands = read.commands
                self.items = read.items
                completion?(read.commands)
            }
        }
    }

    func run(_ id: Int) {
        guard let element = items[id]?.element else { return }
        DesktopAX.queue.async { element.perform(kAXPressAction) }
    }

    /// Presses the enabled menu item with this shortcut (⌘C, ⌘[…). False when the app has none, so the caller
    /// can send the keys instead.
    func runShortcut(character: String, modifiers: Int = 0, completion: @escaping @MainActor (Bool) -> Void) {
        guard let pid else { return completion(false) }
        DesktopAX.queue.async {
            let found = Self.findShortcut(pid: pid, character: character.uppercased(), modifiers: modifiers)
            let pressed = found?.perform(kAXPressAction) ?? false
            Task { @MainActor in completion(pressed) }
        }
    }

    /// Presses the front window's own Back button (a toolbar arrow), for apps without a Back menu item. Looks at
    /// the window's first few hundred elements, top first. False when there is none.
    func pressBackButton(completion: @escaping @MainActor (Bool) -> Void) {
        guard let pid else { return completion(false) }
        DesktopAX.queue.async {
            let pressed = Self.findBackButton(pid: pid)?.perform(kAXPressAction) ?? false
            Task { @MainActor in completion(pressed) }
        }
    }

    nonisolated private static func findBackButton(pid: pid_t) -> AXElement? {
        guard let window = DesktopAX.frontWindow(of: AXElement.application(pid)) else { return nil }
        var queue = [window]
        var index = 0
        let deadline = Date().addingTimeInterval(0.25)
        while index < queue.count, index < 400, Date() < deadline {
            let element = queue[index]
            index += 1
            if AXRoles.isBackButton(role: element.role,
                                    labels: [element.string(kAXDescriptionAttribute), element.title,
                                             element.string(kAXHelpAttribute)],
                                    identifier: element.string(kAXIdentifierAttribute)),
               element.bool(kAXEnabledAttribute) != false {
                return element
            }
            // Pages are not searched: a link called "Back" inside a page is the page's, not the app's.
            if element.role != "AXWebArea" { queue.append(contentsOf: element.children) }
        }
        return nil
    }

    nonisolated private static func menuBar(_ pid: pid_t) -> [AXElement] {
        AXElement.application(pid).element(kAXMenuBarAttribute)?.children.dropFirst().map { $0 } ?? []
    }

    nonisolated private static func read(pid: pid_t)
        -> (commands: [AppCommand], items: [Int: (element: AXElement, character: String?, modifiers: Int)]) {
        var commands: [AppCommand] = []
        var items: [Int: (element: AXElement, character: String?, modifiers: Int)] = [:]
        let deadline = Date().addingTimeInterval(timeBudget)
        func walk(_ menu: AXElement, path: [String], depth: Int) {
            for item in menu.children where commands.count < itemLimit && Date() < deadline {
                guard let title = item.title, !title.isEmpty else { continue }
                if let submenu = item.children.first(where: { $0.role == kAXMenuRole }) {
                    if depth < 3 { walk(submenu, path: path + [title], depth: depth + 1) }
                    continue
                }
                let character = item.string(kAXMenuItemCmdCharAttribute)
                let modifiers = item.int(kAXMenuItemCmdModifiersAttribute) ?? 0
                let id = commands.count
                commands.append(AppCommand(id: id, title: title, path: path,
                                           shortcut: AppCommandSearch.shortcutText(character: character, modifiers: modifiers),
                                           enabled: item.bool(kAXEnabledAttribute) ?? true))
                items[id] = (item, character, modifiers)
            }
        }
        for top in menuBar(pid) {
            guard let title = top.title, let menu = top.children.first else { continue }
            walk(menu, path: [title], depth: 1)
        }
        return (commands, items)
    }

    nonisolated private static func findShortcut(pid: pid_t, character: String, modifiers: Int) -> AXElement? {
        let deadline = Date().addingTimeInterval(timeBudget)
        func search(_ menu: AXElement, depth: Int) -> AXElement? {
            for item in menu.children where Date() < deadline {
                if let submenu = item.children.first(where: { $0.role == kAXMenuRole }) {
                    if depth < 3, let found = search(submenu, depth: depth + 1) { return found }
                    continue
                }
                guard item.string(kAXMenuItemCmdCharAttribute)?.uppercased() == character,
                      (item.int(kAXMenuItemCmdModifiersAttribute) ?? 0) == modifiers,
                      item.bool(kAXEnabledAttribute) != false else { continue }
                return item
            }
            return nil
        }
        for top in menuBar(pid) {
            if let menu = top.children.first, let found = search(menu, depth: 1) { return found }
        }
        return nil
    }
}
