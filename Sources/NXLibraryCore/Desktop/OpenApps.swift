import CoreGraphics
import Foundation

/// Which of the Mac's apps count as open on the home (Return to app, the running dot): a regular app whose process
/// is alive, that SwiftDeck is not closing, and that has a window to return to. An app that quits slowly, or keeps
/// running without windows (Chrome with background apps), is not open: choosing it opens it again.
public enum OpenApps {
    public struct Process: Equatable, Sendable {
        public let bundleID: String
        public let pid: Int32
        public let isRegular: Bool
        public let isTerminated: Bool

        public init(bundleID: String, pid: Int32, isRegular: Bool, isTerminated: Bool) {
            self.bundleID = bundleID
            self.pid = pid
            self.isRegular = isRegular
            self.isTerminated = isTerminated
        }
    }

    /// One entry of the window server's list (`CGWindowListCopyWindowInfo`).
    public struct Window: Equatable, Sendable {
        public let pid: Int32
        public let layer: Int
        public let size: CGSize
        public let alpha: Double

        public init(pid: Int32, layer: Int, size: CGSize, alpha: Double) {
            self.pid = pid
            self.layer = layer
            self.size = size
            self.alpha = alpha
        }

        /// A window the person can go back to: an ordinary one (layer 0, minimised or on another Space too), not
        /// invisible and not a sliver some apps keep for themselves.
        public var counts: Bool { layer == 0 && alpha > 0 && size.width >= 50 && size.height >= 50 }
    }

    /// The apps whose process is alive (to close or before uninstalling).
    public static func running(_ processes: [Process]) -> Set<String> {
        Set(processes.filter { $0.isRegular && !$0.isTerminated }.map(\.bundleID))
    }

    /// The apps the home shows as open.
    public static func open(_ processes: [Process], windows: [Window], closing: Set<String>) -> Set<String> {
        let windowed = Set(windows.filter(\.counts).map(\.pid))
        return Set(processes.filter {
            $0.isRegular && !$0.isTerminated && !closing.contains($0.bundleID) && windowed.contains($0.pid)
        }.map(\.bundleID))
    }
}
