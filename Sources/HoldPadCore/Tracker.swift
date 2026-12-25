import Foundation

public struct Touch: Equatable {
    public var id: Int
    /// 0…1 from the left, and 0…1 from the bottom.
    public var x: Double
    public var y: Double
    public init(id: Int, x: Double, y: Double) { self.id = id; self.x = x; self.y = y }
}

/// Which part of the pad does what, for one layout.
public struct PadGeometry {
    /// The standard size of a slider, and the sizes that can be chosen.
    public static func standardSize(_ edge: PadEdge) -> Double { edge == .bottom ? 0.14 : 0.10 }
    public static func sizes(_ edge: PadEdge) -> ClosedRange<Double> { edge == .bottom ? 0.10...0.35 : 0.07...0.25 }
    public static let rowHeight = 0.22
    /// Width / height of a trackpad. Strokes are stretched by this so circles are round.
    public static let aspect = 1.6

    public enum Zone: Equatable { case edge(PadEdge), button(Int), middle }

    let layout: PadLayout
    public init(_ layout: PadLayout) { self.layout = layout }

    /// The depth of a slider's zone, or 0 when the slider is off.
    public func size(_ edge: PadEdge) -> Double {
        layout[edge].kind == .off ? 0 : layout[edge].size ?? Self.standardSize(edge)
    }

    /// Horizontal extent of every button. The row only gives way to edges that are in use.
    public var buttonRanges: [ClosedRange<Double>] {
        guard layout.buttonsEnabled, !layout.buttons.isEmpty else { return [] }
        let start = size(.left)
        let end = 1 - size(.right)
        let widths = layout.buttons.map { layout.buttons.count <= 3 ? max($0.width, 0.1) : 1 }
        let total = widths.reduce(0, +)
        var x = start
        return widths.map { w in
            let next = x + (end - start) * w / total
            defer { x = next }
            return x...next
        }
    }

    /// The button for a finger already on the row. Straying a little below the row is forgiven;
    /// further down is nil, which is how to change your mind.
    func button(x: Double, y: Double, wasOn: Bool) -> Int? {
        let ranges = buttonRanges
        guard let first = ranges.first, let last = ranges.last, y > 1 - Self.rowHeight - (wasOn ? 0.06 : 0) else { return nil }
        let inside = min(max(x, first.lowerBound), last.upperBound)
        return ranges.firstIndex { $0.contains(inside) }
    }

    /// nil means this spot is switched off and stays with macOS.
    public func zone(x: Double, y: Double) -> Zone? {
        if layout.left.kind != .off, x < size(.left) { return .edge(.left) }
        if layout.right.kind != .off, x > 1 - size(.right) { return .edge(.right) }
        if y > 1 - Self.rowHeight, let i = buttonRanges.firstIndex(where: { $0.contains(x) }) { return .button(i) }
        if layout.bottom.kind != .off, y < size(.bottom) { return .edge(.bottom) }
        return layout.drawingEnabled ? .middle : nil
    }
}

public enum PadEvent: Equatable {
    case sliderBegan(PadEdge)
    /// Positive is up or right.
    case sliderStep(PadEdge, Int)
    case buttonTouched(Int)
    /// The finger slid off the row, so lifting it runs nothing.
    case buttonLeft
    case buttonPressed(Int)
    case strokeChanged([PadPoint])
    case strokeEnded([PadPoint])
    /// The current touch is over, or was handed back to macOS.
    case ended
}

/// Turns raw touch frames from one trackpad into pad events, and decides who owns each touch.
public struct TouchTracker {
    enum State {
        case idle
        /// macOS owns everything until all fingers are lifted.
        case system
        case slider(PadEdge, last: Double)
        /// `spent` means lifting will not press anything, because a click already did.
        case button(Int?, spent: Bool)
        case middle([PadPoint], drawing: Bool)
    }

    static let drawTravel = 0.04
    static let minimumStroke = 0.25

    private var state = State.idle
    private var finger = 0
    private var swallowTapUntil = -Double.infinity

    public init() {}

    /// While true, the pointer must stay put.
    public var ownsTouch: Bool {
        switch state { case .idle, .system: return false; default: return true }
    }

    public mutating func update(_ touches: [Touch], held: Bool, time: Double, layout: PadLayout) -> [PadEvent] {
        guard held else {
            // A finger already down when the key goes down keeps moving the pointer.
            defer { state = touches.isEmpty ? .idle : .system }
            return ownsTouch ? [.ended] : []
        }
        if touches.isEmpty { return lift(time) }
        if case .system = state { return [] }
        if touches.count > 1 || (ownsTouch && touches[0].id != finger) {
            defer { state = .system }
            return ownsTouch ? [.ended] : []
        }

        let touch = touches[0]
        let geometry = PadGeometry(layout)
        let point = PadPoint(touch.x * PadGeometry.aspect, touch.y)

        switch state {
        case .system: return []

        case .idle:
            finger = touch.id
            swallowTapUntil = -.infinity
            switch geometry.zone(x: touch.x, y: touch.y) {
            case nil:
                state = .system
                return []
            case .edge(let edge):
                state = .slider(edge, last: edge == .bottom ? touch.x : touch.y)
                return [.sliderBegan(edge)]
            case .button(let i):
                state = .button(i, spent: false)
                return [.buttonTouched(i)]
            case .middle:
                state = .middle([point], drawing: false)
                return []
            }

        case .slider(let edge, let last):
            let position = edge == .bottom ? touch.x : touch.y
            let size = layout[edge].kind.stepSize
            let steps = Int(((position - last) / size).rounded(.towardZero))
            guard steps != 0 else { return [] }
            state = .slider(edge, last: last + Double(steps) * size)
            return [.sliderStep(edge, steps)]

        case .button(let i, let spent):
            let now = geometry.button(x: touch.x, y: touch.y, wasOn: i != nil)
            guard now != i else { return [] }
            state = .button(now, spent: spent)
            return [now.map(PadEvent.buttonTouched) ?? .buttonLeft]

        case .middle(var points, let drawing):
            guard points[points.count - 1].distance(to: point) > 0.004 else { return [] }
            points.append(point)
            let now = drawing || points[0].distance(to: point) > Self.drawTravel
            state = .middle(points, drawing: now)
            return now ? [.strokeChanged(points)] : []
        }
    }

    private mutating func lift(_ time: Double) -> [PadEvent] {
        defer { state = .idle }
        switch state {
        case .idle, .system: return []
        case .slider:
            swallowTapUntil = time + 0.4
            return [.ended]
        case .button(let i, let spent):
            swallowTapUntil = time + 0.4
            if let i, !spent { return [.buttonPressed(i), .ended] }
            return [.ended]
        case .middle(let points, let drawing):
            guard drawing else { return [.ended] }
            swallowTapUntil = time + 0.4
            return ShapeMatcher.pathLength(points) >= Self.minimumStroke ? [.strokeEnded(points), .ended] : [.ended]
        }
    }

    /// The activation key went up: whatever is on the pad belongs to macOS until it is lifted.
    public mutating func release() {
        if ownsTouch { state = .system }
    }

    /// Call for every mouse-down. Says whether to hide it from apps, and what it triggers.
    public mutating func click(time: Double) -> (swallow: Bool, events: [PadEvent]) {
        switch state {
        case .system: return (false, [])
        case .idle: return (time < swallowTapUntil, [])
        case .slider: return (true, [])
        case .button(let i, _):
            state = .button(i, spent: true)
            return (true, i.map { [.buttonPressed($0)] } ?? [])
        case .middle(_, let drawing):
            if drawing { return (true, []) }
            // A still finger in the middle is an ordinary click, and may become a drag.
            state = .system
            return (false, [.ended])
        }
    }
}
