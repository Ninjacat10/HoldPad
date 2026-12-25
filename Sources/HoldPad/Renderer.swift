import AppKit
import HoldPadCore
import SwiftUI

/// `HoldPad --render <folder>` writes pictures of the app's screens, with sample settings, for the
/// README and for looking over UI changes. It does not touch the user's own settings.
enum Renderer {
    static func run(folder: URL) -> Never {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let store = SettingsStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let circle = (0...60).map { i in
            let a = Double(i) / 60 * 2 * .pi
            return PadPoint(0.8 + 0.3 * sin(a), 0.42 + 0.3 * cos(a))
        }
        for template in Templates.all.prefix(3) { LayoutFile(layout: template, allShapes: []).merge(into: &store.settings) }
        let layout = store.settings.layouts[0]
        let controller = PadController(store: store)

        func indicator(_ content: IndicatorContent) -> some View {
            let model = IndicatorModel()
            model.content = content
            return IndicatorView(model: model)
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let page = NSSize(width: 780, height: 640)
        save(GeneralTab(store: store, controller: controller), page, "settings-general", folder)
        save(LayoutsTab(store: store).padding().background(Color(nsColor: .windowBackgroundColor)), NSSize(width: 780, height: 980), "settings-layouts", folder)
        save(ShapesTab(store: store, controller: controller), page, "settings-shapes", folder)
        save(Form { LoginProblem(text: LoginProblem.staleEntry) }.formStyle(.grouped), NSSize(width: 780, height: 160), "settings-login-problem", folder)
        save(TeachSheet(store: store, controller: controller), nil, "settings-teach", folder)
        save(TrySheet(store: store, controller: controller), nil, "settings-try", folder)
        save(indicator(.slider(.seek, nil, travel: 3)), nil, "indicator-seek", folder)
        save(indicator(.result(Action(.missionControl), store.settings.shapes[0])), nil, "indicator-result", folder)
        save(indicator(.slider(.volume, 0.6, travel: 0)), nil, "indicator-slider", folder)
        save(indicator(.buttons(layout, 1)), nil, "indicator-buttons", folder)
        save(indicator(.stroke(circle)), nil, "indicator-stroke", folder)
        save(indicator(.pad(layout, .slider(.right, 0.6))), nil, "indicator-pad", folder)
        var wide = layout
        for edge in PadEdge.allCases { wide[edge].size = PadGeometry.sizes(edge).upperBound }
        save(indicator(.pad(wide, .slider(.right, 0.6))), nil, "indicator-pad-widest", folder)
        for edge in PadEdge.allCases { wide[edge].size = PadGeometry.sizes(edge).lowerBound }
        save(indicator(.pad(wide, .slider(.right, 0.6))), nil, "indicator-pad-narrowest", folder)
        exit(0)
    }

    private static func save(_ view: some View, _ size: NSSize?, _ name: String, _ folder: URL) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: .init(origin: .zero, size: size ?? host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        if size == nil { window.isOpaque = false; window.backgroundColor = .clear }
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
