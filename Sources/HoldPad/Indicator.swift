import AppKit
import HoldPadCore
import SwiftUI

/// The small on-screen display. It never takes focus or clicks.
final class Indicator {
    private let model = IndicatorModel()
    private var panel: NSPanel?
    private var hiding: DispatchWorkItem?

    func showPad(_ layout: PadLayout, position: IndicatorPosition) {
        show(.pad(layout, .none), position)
    }

    func showSlider(_ layout: PadLayout, _ edge: PadEdge, level: Double?, travel: Int, style: IndicatorStyle, position: IndicatorPosition) {
        present(style, position, layout, .slider(edge, level), alone: .slider(layout[edge].kind, level, travel: travel))
    }

    func showButton(_ layout: PadLayout, _ index: Int, style: IndicatorStyle, position: IndicatorPosition) {
        present(style, position, layout, .button(index), alone: .buttons(layout, index))
    }

    func showStroke(_ layout: PadLayout, _ points: [PadPoint], style: IndicatorStyle, position: IndicatorPosition) {
        present(style, position, layout, .stroke(points), alone: .stroke(points))
    }

    func showResult(_ action: Action, shape: PadShape? = nil, style: IndicatorStyle, position: IndicatorPosition) {
        guard style != .hidden else { return }
        show(.result(action, shape), position)
    }

    /// Shown even when the indicator is hidden: it explains why nothing happened.
    func showMessage(_ text: String, symbol: String = "lock.fill", position: IndicatorPosition) {
        show(.message(text, symbol), position)
    }

    /// The touch ended: fades out soon, or goes back to the idle pad.
    func finish(style: IndicatorStyle) {
        if style == .fullPad, case .pad(let layout, _) = model.content {
            model.content = .pad(layout, .none)
            return
        }
        if case .message = model.content { hide(after: 1.5) } else { hide(after: 0.6) }
    }

    func hide() {
        if case .message = model.content { return }
        hide(after: 0.15)
    }

    private func present(_ style: IndicatorStyle, _ position: IndicatorPosition, _ layout: PadLayout,
                         _ highlight: PadHighlight, alone: IndicatorContent) {
        switch style {
        case .hidden: break
        case .active: show(alone, position)
        case .fullPad: show(.pad(layout, highlight), position)
        }
    }

    private func show(_ content: IndicatorContent, _ position: IndicatorPosition) {
        hiding?.cancel()
        hiding = nil
        model.content = content
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let size = panel.contentView?.fittingSize ?? .zero
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        var origin: CGPoint
        switch position {
        case .bottom: origin = CGPoint(x: area.midX - size.width / 2, y: area.minY + 40)
        case .pointer: origin = CGPoint(x: pointer.x + 24, y: pointer.y - size.height - 12)
        }
        origin.x = min(max(origin.x, area.minX + 8), area.maxX - size.width - 8)
        origin.y = min(max(origin.y, area.minY + 8), area.maxY - size.height - 8)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    private func hide(after delay: Double) {
        hiding?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let panel = self.panel else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                if self?.hiding != nil { panel.orderOut(nil) }
            })
        }
        hiding = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: IndicatorView(model: model))
        return panel
    }
}

enum PadHighlight: Equatable {
    case none, slider(PadEdge, Double?), button(Int), stroke([PadPoint])
}

enum IndicatorContent: Equatable {
    case empty
    case slider(SliderKind, Double?, travel: Int)
    case buttons(PadLayout, Int)
    case stroke([PadPoint])
    case result(Action, PadShape?)
    case message(String, String)
    case pad(PadLayout, PadHighlight)
}

final class IndicatorModel: ObservableObject {
    @Published var content = IndicatorContent.empty
}

struct IndicatorView: View {
    @ObservedObject var model: IndicatorModel

    var body: some View {
        content
            .padding(14)
            .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14)))
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
            .fixedSize()
    }

    @ViewBuilder private var content: some View {
        switch model.content {
        case .empty: EmptyView()
        case .slider(.seek, _, let travel) where travel != 0:
            Label("\(travel > 0 ? "Forward" : "Back") \(Int(Double(abs(travel)) * ActionRunner.seekSeconds)) s",
                  systemImage: travel > 0 ? "forward.fill" : "backward.fill").font(.title3).monospacedDigit()
        case .slider(let kind, let level, _):
            HStack(spacing: 12) {
                Image(systemName: kind.symbol).frame(width: 24)
                if let level {
                    LevelBar(level: level).frame(width: 180, height: 8)
                    Text("\(Int((level * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                } else {
                    Text(kind.title)
                }
            }
        case .buttons(let layout, let index):
            HStack(spacing: 8) {
                ForEach(Array(layout.buttons.enumerated()), id: \.element.id) { i, button in
                    VStack(spacing: 5) {
                        Image(systemName: button.action.kind.symbol).font(.title3)
                        Text(button.action.title).font(.caption2).lineLimit(1)
                    }
                    .frame(width: 84, height: 52)
                    .background(i == index ? Color.accentColor : .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        case .stroke(let points):
            StrokeShape(points: points, fit: false).stroke(Color.accentColor, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .frame(width: 208, height: 130)
                .overlay {
                    if let tip = points.last {
                        Circle().fill(.white).frame(width: 9, height: 9)
                            .position(x: tip.x / PadGeometry.aspect * 208, y: (1 - tip.y) * 130)
                    }
                }
        case .result(let action, let shape):
            HStack(spacing: 10) {
                if let shape {
                    StrokeShape(points: shape.samples.first ?? [], fit: true)
                        .stroke(Color.accentColor, style: .init(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).frame(width: 24, height: 22)
                    Text(shape.name)
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                }
                Label(action.title, systemImage: action.kind.symbol)
            }
            .font(.title3)
        case .message(let text, let symbol):
            Label(text, systemImage: symbol)
        case .pad(let layout, let highlight):
            PadView(layout: layout, highlight: highlight).frame(width: 352, height: 220)
        }
    }
}

private struct LevelBar: View {
    let level: Double
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(Color.accentColor).frame(width: box.size.width * min(max(level, 0), 1))
            }
        }
    }
}

/// A drawing on the pad. `fit` scales it to fill the frame; otherwise it sits where it was drawn.
struct StrokeShape: SwiftUI.Shape {
    let points: [PadPoint]
    let fit: Bool

    func path(in rect: CGRect) -> Path {
        guard points.count > 1 else { return Path() }
        let xs = points.map(\.x), ys = points.map(\.y)
        let place: (PadPoint) -> CGPoint
        if fit {
            let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
            let scale = min(rect.width / max(maxX - minX, 0.001), rect.height / max(maxY - minY, 0.001))
            place = { CGPoint(x: rect.midX + ($0.x - (minX + maxX) / 2) * scale, y: rect.midY - ($0.y - (minY + maxY) / 2) * scale) }
        } else {
            place = { CGPoint(x: rect.minX + $0.x / PadGeometry.aspect * rect.width, y: rect.maxY - $0.y * rect.height) }
        }
        return Path { path in
            path.move(to: place(points[0]))
            points.dropFirst().forEach { path.addLine(to: place($0)) }
        }
    }
}

/// A picture of the trackpad with a layout's zones. Shared by the indicator and Settings.
struct PadView: View {
    let layout: PadLayout
    var highlight = PadHighlight.none

    var body: some View {
        GeometryReader { box in
            let w = box.size.width, h = box.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.primary.opacity(0.07))
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.primary.opacity(0.2))
                ForEach(PadEdge.allCases, id: \.self) { edge in
                    if layout[edge].kind != .off { slider(edge, w, h) }
                }
                ForEach(Array(PadGeometry(layout).buttonRanges.enumerated()), id: \.offset) { i, range in
                    zone(active: highlight == .button(i)) {
                        Image(systemName: layout.buttons[i].action.kind.symbol)
                    }
                    .frame(width: (range.upperBound - range.lowerBound) * w - 4, height: PadGeometry.rowHeight * h - 6)
                    .offset(x: range.lowerBound * w + 2, y: 4)
                }
                if layout.drawingEnabled, highlight == .none {
                    Image(systemName: "scribble.variable").font(.title2).foregroundStyle(.tertiary)
                        .position(x: w / 2, y: h * 0.56)
                }
                if case .stroke(let points) = highlight {
                    StrokeShape(points: points, fit: false)
                        .stroke(Color.accentColor, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private func slider(_ edge: PadEdge, _ w: Double, _ h: Double) -> some View {
        var active = false, level: Double?
        if case .slider(edge, let l) = highlight { active = true; level = l }
        let geometry = PadGeometry(layout)
        let side = geometry.size(edge) * w - 6
        // The bottom slider runs between the side sliders, as the zones do.
        let from = layout.left.kind == .off ? 4 : geometry.size(.left) * w + 2
        let to = layout.right.kind == .off ? w - 4 : w - geometry.size(.right) * w - 2
        let size = edge == .bottom ? CGSize(width: to - from, height: geometry.size(.bottom) * h - 6)
                                   : CGSize(width: side, height: h - 8)
        let origin = edge == .left ? CGPoint(x: 4, y: 4) : edge == .right ? CGPoint(x: w - side - 4, y: 4)
                                   : CGPoint(x: from, y: h - size.height - 4)
        return zone(active: active) {
            VStack(spacing: 4) {
                Image(systemName: layout[edge].kind.symbol)
                if let level, edge != .bottom { Text("\(Int((level * 100).rounded()))").font(.caption2).monospacedDigit() }
            }
        }
        .frame(width: size.width, height: size.height)
        .offset(x: origin.x, y: origin.y)
    }

    private func zone<Content: View>(active: Bool, @ViewBuilder content: () -> Content) -> some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(active ? Color.accentColor : .primary.opacity(0.12))
            .overlay(content().foregroundStyle(active ? .white : .primary))
    }
}
