import Foundation

/// The Mac's own power actions a controller can reach: the app menu's Power pills and TV mode's quick menu.
enum MacPower {
    /// Sleep, as from the Apple menu (`pmset sleepnow` needs no administrator). Not waited for: the Mac sleeps.
    static func sleep() {
        let sleep = Process()
        sleep.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        sleep.arguments = ["sleepnow"]
        try? sleep.run()
    }
}
