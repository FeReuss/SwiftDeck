import CoreGraphics

/// Something the left stick can land on in an app, with its frame in screen coordinates (y down, as AX gives).
public struct FocusCandidate: Equatable, Sendable {
    public let id: Int
    public let frame: CGRect

    public init(id: Int, frame: CGRect) {
        self.id = id
        self.frame = frame
    }
}

/// Spatial navigation, as a TV's focus engine: from the current frame, the nearest candidate that lies in the
/// pressed direction, preferring those in line with it.
public enum SpatialFocus {
    /// How much a sideways offset costs against distance along the direction.
    public static let crossWeight: CGFloat = 2.5

    public static func next(from current: CGRect, direction: MoveDirection,
                            among candidates: [FocusCandidate]) -> FocusCandidate? {
        candidates
            .filter { $0.frame != current && lies($0.frame, direction, of: current) }
            .min { score($0.frame, from: current, direction) < score($1.frame, from: current, direction) }
    }

    /// Where focus starts in a window: the candidate nearest its top-left corner, reading order.
    public static func initial(among candidates: [FocusCandidate], in viewport: CGRect) -> FocusCandidate? {
        candidates
            .filter { $0.frame.intersects(viewport) }
            .min { ($0.frame.minY - viewport.minY) * 2 + ($0.frame.minX - viewport.minX)
                < ($1.frame.minY - viewport.minY) * 2 + ($1.frame.minX - viewport.minX) }
    }

    static func lies(_ frame: CGRect, _ direction: MoveDirection, of current: CGRect) -> Bool {
        switch direction {
        case .right: return frame.midX > current.midX + 1 && frame.maxX > current.maxX
        case .left: return frame.midX < current.midX - 1 && frame.minX < current.minX
        case .down: return frame.midY > current.midY + 1 && frame.maxY > current.maxY
        case .up: return frame.midY < current.midY - 1 && frame.minY < current.minY
        }
    }

    static func score(_ frame: CGRect, from current: CGRect, _ direction: MoveDirection) -> CGFloat {
        let along: CGFloat
        let cross: CGFloat
        switch direction {
        case .right:
            along = max(0, frame.minX - current.maxX)
            cross = gap(frame.minY...frame.maxY, current.minY...current.maxY)
        case .left:
            along = max(0, current.minX - frame.maxX)
            cross = gap(frame.minY...frame.maxY, current.minY...current.maxY)
        case .down:
            along = max(0, frame.minY - current.maxY)
            cross = gap(frame.minX...frame.maxX, current.minX...current.maxX)
        case .up:
            along = max(0, current.minY - frame.maxY)
            cross = gap(frame.minX...frame.maxX, current.minX...current.maxX)
        }
        // Centre distance breaks ties between candidates that both overlap the current one's span.
        let centres = hypot(frame.midX - current.midX, frame.midY - current.midY)
        return along + cross * crossWeight + centres * 0.05
    }

    /// Distance between two ranges; 0 when they overlap.
    static func gap(_ a: ClosedRange<CGFloat>, _ b: ClosedRange<CGFloat>) -> CGFloat {
        if a.overlaps(b) { return 0 }
        return a.lowerBound > b.upperBound ? a.lowerBound - b.upperBound : b.lowerBound - a.upperBound
    }
}
