import Foundation

public struct PadPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    func distance(to p: PadPoint) -> Double { hypot(x - p.x, y - p.y) }
}

/// A one-stroke shape, taught by drawing it a few times.
public struct PadShape: Codable, Equatable, Identifiable {
    public static let samplesNeeded = 3

    public var id: UUID
    public var name: String
    /// Each sample is already normalized by `ShapeMatcher.normalize`.
    public var samples: [[PadPoint]]

    public init(name: String, samples: [[PadPoint]]) {
        id = UUID(); self.name = name; self.samples = samples
    }

    /// Circle, Check and Z, ready to use. The circle works in both directions, from near the top.
    public static let starters: [PadShape] = {
        func shape(_ n: Int, _ name: String, _ drawings: [[PadPoint]]) -> PadShape {
            var shape = PadShape(name: name, samples: drawings.compactMap(ShapeMatcher.normalize))
            // Fixed ids, so shared layouts find these shapes on every Mac.
            shape.id = UUID(uuidString: "401D0AD0-0000-4000-8000-00000000000\(n)")!
            return shape
        }
        let circles = [1.0, -1.0].flatMap { direction in
            [0.0, -30, 30].map { start in
                (0...60).map { i -> PadPoint in
                    let a = (start + direction * Double(i) * 6) * .pi / 180
                    return PadPoint(sin(a), cos(a))
                }
            }
        }
        let checks = [(0.35, 0.4, 0.95), (0.3, 0.3, 0.8), (0.4, 0.5, 0.8)].map { x, drop, rise in
            [PadPoint(0, drop), PadPoint(x, 0), PadPoint(1, rise)]
        }
        let zeds = [1.0, 0.75, 1.3].map { h in [PadPoint(0, h), PadPoint(1, h), PadPoint(0, 0), PadPoint(1, 0)] }
        return [shape(1, "Circle", circles), shape(2, "Check", checks), shape(3, "Z", zeds)]
    }()
}

/// Template matcher in the spirit of the "$1" recognizer, except that size is scaled evenly (so
/// straight lines stay lines) and only a small tilt is forgiven (so direction carries meaning).
public enum ShapeMatcher {
    static let count = 48
    /// Mean point distance, in units of the shape's larger side, below which a drawing matches.
    public static let matchLimit = 0.13
    /// A runner-up this close makes the drawing ambiguous, so nothing runs.
    static let margin = 0.03
    static let similarLimit = 0.15

    public static func pathLength(_ p: [PadPoint]) -> Double {
        zip(p, p.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    /// Evenly spaced points, centered on the origin, with the larger side scaled to 1.
    public static func normalize(_ raw: [PadPoint]) -> [PadPoint]? {
        let total = pathLength(raw)
        guard raw.count >= 2, total > 0, total.isFinite else { return nil }
        let step = total / Double(count - 1)
        var out = [raw[0]], previous = raw[0], carried = 0.0
        for point in raw.dropFirst() {
            var d = previous.distance(to: point)
            while d > 0, carried + d >= step, out.count < count {
                let t = (step - carried) / d
                previous = PadPoint(previous.x + t * (point.x - previous.x), previous.y + t * (point.y - previous.y))
                out.append(previous)
                carried = 0
                d = previous.distance(to: point)
            }
            carried += d
            previous = point
        }
        while out.count < count { out.append(raw[raw.count - 1]) }

        let xs = out.map(\.x), ys = out.map(\.y)
        let size = max(xs.max()! - xs.min()!, ys.max()! - ys.min()!)
        guard size > 0 else { return nil }
        let cx = xs.reduce(0, +) / Double(count), cy = ys.reduce(0, +) / Double(count)
        return out.map { PadPoint(($0.x - cx) / size, ($0.y - cy) / size) }
    }

    /// Mean distance between two normalized strokes, at the best tilt within ±15°.
    static func distance(_ a: [PadPoint], _ b: [PadPoint]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return .infinity }
        return stride(from: -15.0, through: 15, by: 5).map { degrees in
            let c = cos(degrees * .pi / 180), s = sin(degrees * .pi / 180)
            return zip(a, b).reduce(0) { sum, pair in
                sum + PadPoint(pair.0.x * c - pair.0.y * s, pair.0.x * s + pair.0.y * c).distance(to: pair.1)
            } / Double(a.count)
        }.min()!
    }

    static func distance(_ stroke: [PadPoint], to shape: PadShape) -> Double {
        shape.samples.map { distance(stroke, $0) }.min() ?? .infinity
    }

    /// The shape that clearly matches, or nil. It never guesses between two close candidates.
    public static func match(_ raw: [PadPoint], in shapes: [PadShape]) -> PadShape? {
        guard let stroke = normalize(raw) else { return nil }
        let ranked = shapes.map { ($0, distance(stroke, to: $0)) }.sorted { $0.1 < $1.1 }
        guard let best = ranked.first, best.1 < matchLimit else { return nil }
        if ranked.count > 1, ranked[1].1 - best.1 < margin { return nil }
        return best.0
    }

    /// An existing shape that the new samples could be confused with.
    public static func similar(to samples: [[PadPoint]], in shapes: [PadShape]) -> PadShape? {
        shapes.first { shape in samples.contains { distance($0, to: shape) < similarLimit } }
    }

    /// Whether a new teaching sample agrees with the ones already drawn.
    public static func isConsistent(_ sample: [PadPoint], with others: [[PadPoint]]) -> Bool {
        others.allSatisfy { distance(sample, $0) < 0.2 }
    }
}
