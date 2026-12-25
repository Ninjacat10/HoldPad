import Foundation
import HoldPadCore

// Run with `swift run HoldPadChecks`. Exits with 1 if anything fails.
var failures = 0, total = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    total += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}

/// Drives a tracker the way a trackpad would.
struct Pad {
    var tracker = TouchTracker()
    var layout = PadLayout(name: "Test")
    var time = 0.0
    var held = true
    mutating func touch(_ points: (Double, Double)...) -> [PadEvent] {
        time += 0.01
        return tracker.update(points.enumerated().map { Touch(id: $0.offset + 1, x: $0.element.0, y: $0.element.1) }, held: held, time: time, layout: layout)
    }
    mutating func lift() -> [PadEvent] { touch() }
}
func points(_ n: Int, _ f: (Double) -> (Double, Double)) -> [PadPoint] {
    (0..<n).map { let p = f(Double($0) / Double(n - 1)); return PadPoint(p.0, p.1) }
}

// Activation key
check(HoldKey.isHeld([.rightCommand], flags: 0x100010), "right command")
check(!HoldKey.isHeld([.rightCommand], flags: 0x100008), "left command is not right command")
check(HoldKey.isHeld([.anyCommand], flags: 0x100008), "either command")
check(!HoldKey.isHeld([.rightCommand, .fn], flags: 0x100010), "a combination needs every key")
check(HoldKey.isHeld([.leftControl], flags: 0x40101) && !HoldKey.isHeld([.leftControl], flags: 0x42100), "left control")
check(!HoldKey.isHeld([], flags: .max), "no keys never activates")
check(!SliderKind.volume.needsPermission && !ActionKind.playPause.needsPermission && ActionKind.copy.needsPermission, "what needs permission")

// Without the key, everything belongs to macOS
do {
    var pad = Pad(); pad.held = false
    check(pad.touch((0.05, 0.5)).isEmpty && !pad.tracker.ownsTouch, "not held")
    pad.held = true
    check(pad.touch((0.05, 0.8)).isEmpty && !pad.tracker.ownsTouch, "a touch from before the key stays with macOS")
    _ = pad.lift()
    check(pad.touch((0.05, 0.5)) == [.sliderBegan(.left)], "the next touch is ours")
    pad.held = false
    check(pad.touch((0.05, 0.6)) == [.ended] && !pad.tracker.ownsTouch, "letting go of the key gives the touch back")
}

// Sliders
do {
    var pad = Pad()
    check(pad.touch((0.95, 0.5)) == [.sliderBegan(.right)], "right edge")
    check(pad.touch((0.95, 0.51)).isEmpty, "small travel is not a step")
    check(pad.touch((0.95, 0.585)) == [.sliderStep(.right, 2)], "two steps up")
    check(pad.touch((0.5, 0.535)) == [.sliderStep(.right, -1)], "keeps sliding after leaving the edge")
    check(pad.tracker.click(time: pad.time).swallow, "no click while sliding")
    check(pad.lift() == [.ended], "slider ends")
    check(pad.tracker.click(time: pad.time + 0.1).swallow, "the tap-to-click after a slide is hidden")
    check(!pad.tracker.click(time: pad.time + 1).swallow, "later clicks are normal")
    pad.layout.right.kind = .off
    pad.layout.drawingEnabled = false
    check(pad.touch((0.95, 0.5)).isEmpty && !pad.tracker.ownsTouch, "a part that is off belongs to macOS")
}

// Buttons
do {
    var pad = Pad()
    check(pad.touch((0.5, 0.9)) == [.buttonTouched(1)], "middle button")
    check(pad.lift() == [.buttonPressed(1), .ended], "tap presses")
    _ = pad.touch((0.2, 0.9))
    check(pad.touch((0.5, 0.9)) == [.buttonTouched(1)], "moved to the next button")
    check(pad.lift() == [.buttonPressed(1), .ended], "lifting runs the button slid to")
    _ = pad.touch((0.5, 0.9))
    check(pad.touch((0.5, 0.75)).isEmpty, "a little below the row still counts")
    check(pad.touch((0.5, 0.5)) == [.buttonLeft], "sliding off the row")
    check(pad.tracker.ownsTouch && pad.lift() == [.ended], "runs nothing")
    _ = pad.touch((0.5, 0.9)); _ = pad.touch((0.5, 0.5))
    check(pad.touch((0.2, 0.9)) == [.buttonTouched(0)] && pad.lift() == [.buttonPressed(0), .ended], "sliding back on")
    _ = pad.touch((0.5, 0.9))
    check(pad.touch((0.98, 0.9)) == [.buttonTouched(2)], "past the end stays on the last button")
    _ = pad.lift()
    _ = pad.touch((0.5, 0.9))
    let click = pad.tracker.click(time: pad.time)
    check(click.swallow && click.events == [.buttonPressed(1)], "a physical click presses")
    check(pad.lift() == [.ended], "and does not press again on lift")
    _ = pad.touch((0.5, 0.9)); _ = pad.touch((0.2, 0.9)); _ = pad.tracker.click(time: pad.time); _ = pad.touch((0.5, 0.9))
    check(pad.lift() == [.ended], "nothing more runs after a click")
    _ = pad.touch((0.5, 0.9)); pad.held = false
    check(pad.lift() == [.ended], "letting go of the key first runs nothing")
}

// Middle: clicks, drawing, two fingers
do {
    var pad = Pad()
    _ = pad.touch((0.5, 0.5))
    check(!pad.tracker.click(time: pad.time).swallow && !pad.tracker.ownsTouch, "still click passes, and can drag")
    _ = pad.lift()
    _ = pad.touch((0.5, 0.5))
    check(pad.lift() == [.ended] && !pad.tracker.click(time: pad.time).swallow, "tap-to-click in the middle passes")
    _ = pad.touch((0.3, 0.5)); _ = pad.touch((0.4, 0.5)); _ = pad.touch((0.6, 0.5))
    let end = pad.lift()
    if case .strokeEnded(let p)? = end.first { check(p.count == 3, "stroke points") } else { check(false, "stroke ends") }
    _ = pad.touch((0.3, 0.5)); _ = pad.touch((0.4, 0.5))
    check(pad.touch((0.4, 0.5), (0.6, 0.5)) == [.ended] && !pad.tracker.ownsTouch, "two fingers go to macOS")
    check(pad.touch((0.4, 0.5)).isEmpty && !pad.tracker.ownsTouch, "until every finger is up")
}

// Geometry
do {
    var layout = PadLayout(name: "")
    layout.buttons[1].width = 2
    let r = PadGeometry(layout).buttonRanges
    check(abs((r[1].upperBound - r[1].lowerBound) - 0.4) < 1e-9, "button widths")
    layout.left.kind = .off
    check(PadGeometry(layout).buttonRanges[0].lowerBound == 0, "the row fills an unused edge")
    layout.buttons = []
    check(PadGeometry(layout).zone(x: 0.5, y: 0.95) == .middle, "no buttons, no row")
}

// Shapes
do {
    let circle: (Double) -> (Double, Double) = { (cos($0 * 2 * .pi), sin($0 * 2 * .pi)) }
    let tick: (Double) -> (Double, Double) = { $0 < 0.35 ? ($0, 0.5 - $0) : ($0, 0.15 + ($0 - 0.35) * 1.3) }
    let zed: (Double) -> (Double, Double) = { t in t < 1 / 3 ? (t * 3, 1) : t < 2 / 3 ? (2 - t * 3, 2 - t * 3) : (t * 3 - 2, 0) }
    var seed = 7.0
    func wobble() -> Double { seed = (seed * 16807).truncatingRemainder(dividingBy: 2147483647); return (seed / 2147483647 - 0.5) * 0.08 }
    func draw(_ f: @escaping (Double) -> (Double, Double), size: Double = 1, n: Int = 60) -> [PadPoint] {
        points(n) { let p = f($0); return ((p.0 + wobble()) * size + 0.4, (p.1 + wobble()) * size + 0.2) }
    }
    func teach(_ name: String, _ f: @escaping (Double) -> (Double, Double)) -> PadShape {
        PadShape(name: name, samples: (0..<3).map { _ in ShapeMatcher.normalize(draw(f))! })
    }
    let shapes = [teach("circle", circle), teach("check", tick), teach("Z", zed)]
    for (shape, f) in zip(shapes, [circle, tick, zed]) {
        for size in [0.15, 0.4, 1] {
            for n in [15, 60, 200] { check(ShapeMatcher.match(draw(f, size: size, n: n), in: shapes)?.name == shape.name, "\(shape.name) size \(size) points \(n)") }
        }
    }
    check(ShapeMatcher.match(draw { ($0, 0) }, in: shapes) == nil, "a line matches nothing")
    check(ShapeMatcher.match(draw { circle(1 - $0) }, in: shapes) == nil, "direction matters")
    check(ShapeMatcher.match(draw(circle), in: [shapes[0], teach("circle 2", circle)]) == nil, "two alike: no guess")
    check(ShapeMatcher.similar(to: shapes[0].samples, in: [shapes[1], shapes[2]]) == nil, "different shapes")
    check(ShapeMatcher.similar(to: teach("again", circle).samples, in: shapes)?.name == "circle", "warns about a twin")
    let starters = PadShape.starters
    for (shape, f) in zip(starters, [{ circle(0.25 - $0) }, tick, zed]) {
        for size in [0.15, 0.4, 1] { check(ShapeMatcher.match(draw(f, size: size), in: starters)?.name == shape.name, "starter \(shape.name) size \(size)") }
    }
    for start in stride(from: 0.15, through: 0.35, by: 0.05) {
        check(ShapeMatcher.match(draw { circle(start - $0) }, in: starters)?.name == "Circle", "circle clockwise from \(start)")
        check(ShapeMatcher.match(draw { circle(start + $0) }, in: starters)?.name == "Circle", "circle the other way from \(start)")
    }
    check(ShapeMatcher.match(draw { ($0, 0) }, in: starters) == nil, "a line is no starter shape")
    check(ShapeMatcher.normalize([]) == nil && ShapeMatcher.normalize([PadPoint(1, 1), PadPoint(1, 1)]) == nil, "empty strokes")
}

// Settings
do {
    var settings = PadSettings()
    let shape = PadShape(name: "S", samples: [[PadPoint(0, 0), PadPoint(1, 1)]])
    settings.shapes = [shape]
    var browser = PadLayout(name: "Browser", bundleIDs: ["com.apple.Safari"])
    browser.shapeActions[shape.id.uuidString] = Action(.openLink, value: "example.com")
    settings.layouts.append(browser)
    check(settings.layout(for: "com.apple.Safari").name == "Browser", "app layout")
    check(settings.layout(for: "other").name == "Default" && settings.layout(for: nil).name == "Default", "default layout")
    let data = try JSONEncoder().encode(settings)
    check(try JSONDecoder().decode(PadSettings.self, from: data) == settings, "settings survive saving")

    let file = try JSONDecoder().decode(LayoutFile.self, from: JSONEncoder().encode(LayoutFile(layout: browser, allShapes: settings.shapes)))
    var other = PadSettings()
    file.merge(into: &other)
    check(other.shapes == [shape] && other.layouts[1].bundleIDs == ["com.apple.Safari"], "import brings shapes and apps")
    file.merge(into: &other)
    check(other.shapes.count == 1 && other.layouts[2].bundleIDs.isEmpty && other.layouts[2].id != other.layouts[1].id, "second import does not clash")

    let first = PadSettings.firstRun
    check(first.shapes.count == 3 && first.layouts[0].shapeActions.count == 3 && first.layouts[0].bottom.kind == .seek, "first run")
    check(first.layouts[0].buttons.allSatisfy { !$0.action.kind.needsPermission }, "first run works without permission")
    check(first.shapes == PadSettings.firstRun.shapes, "starter shapes keep their ids")

    settings.layouts = []; settings.holdKeys = []
    settings.repair()
    check(settings.layouts.count == 1 && settings.holdKeys == [.rightCommand], "repair")
}

// Slider sizes
do {
    var layout = PadLayout(name: "Wide", bottom: .init(.seek))
    let standard = PadGeometry(layout)
    check(standard.zone(x: 0.09, y: 0.5) == .edge(.left) && standard.zone(x: 0.11, y: 0.5) == .middle, "standard side")
    check(standard.zone(x: 0.5, y: 0.13) == .edge(.bottom) && standard.zone(x: 0.5, y: 0.15) == .middle, "standard bottom")
    layout.left.size = 0.2; layout.bottom.size = 0.3
    let wide = PadGeometry(layout)
    check(wide.zone(x: 0.19, y: 0.5) == .edge(.left) && wide.zone(x: 0.21, y: 0.5) == .middle, "wider left")
    check(wide.zone(x: 0.89, y: 0.5) == .middle && wide.zone(x: 0.91, y: 0.5) == .edge(.right), "the right side keeps its own size")
    check(wide.zone(x: 0.5, y: 0.29) == .edge(.bottom) && wide.zone(x: 0.5, y: 0.31) == .middle, "taller bottom")
    check(wide.buttonRanges[0].lowerBound == 0.2 && abs(wide.buttonRanges[2].upperBound - 0.9) < 1e-9, "the row gives way")
    var pad = Pad(); pad.layout = layout
    check(pad.touch((0.17, 0.3)).contains(.sliderBegan(.left)) || pad.touch((0.17, 0.4)).contains(.sliderBegan(.left)), "a touch in the wider part moves the slider")
    layout.left.kind = .off
    check(PadGeometry(layout).size(.left) == 0 && PadGeometry(layout).buttonRanges[0].lowerBound == 0, "a slider that is off takes no room")

    var settings = PadSettings(); settings.layouts = [layout]
    settings.layouts[0].left.size = 9; settings.layouts[0].right.size = -1; settings.layouts[0].bottom.size = .nan
    settings.repair()
    check(settings.layouts[0].left.size == 0.25 && settings.layouts[0].right.size == 0.07 && settings.layouts[0].bottom.size == nil, "sizes are kept in range")

    // A file from before sizes existed has no such key.
    let plain = String(decoding: try JSONEncoder().encode(PadSettings.firstRun), as: UTF8.self)
    check(!plain.contains("\"size\""), "standard sizes are not written")
    let old = try JSONDecoder().decode(PadSettings.self, from: Data(plain.utf8))
    check(old.layouts[0].left.size == nil && PadGeometry(old.layouts[0]).size(.left) == 0.10, "older files keep the standard size")
    settings.layouts[0].right.size = 0.18
    check(try JSONDecoder().decode(PadSettings.self, from: JSONEncoder().encode(settings)).layouts[0].right.size == 0.18, "sizes survive saving")
}

print("\(total - failures) of \(total) checks passed")
exit(failures == 0 ? 0 : 1)
