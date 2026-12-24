import AppKit
import HoldPadCore
import SwiftUI

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--diagnose") { Diagnostics.run() }
        if let i = CommandLine.arguments.firstIndex(of: "--render"), CommandLine.arguments.count > i + 1 {
            Renderer.run(folder: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = SettingsStore()
    private lazy var controller = PadController(store: store)
    private var statusItem: NSStatusItem?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMainMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.draw", accessibilityDescription: "HoldPad")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        if !controller.hasPermission { showSettings() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutDown()
        store.saveNow()
    }

    /// Opening the app again while it runs brings up Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let toggle = menu.addItem(withTitle: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.state = store.settings.enabled ? .on : .off
        if !controller.hasPermission {
            menu.addItem(withTitle: "Allow Key Presses…", action: #selector(showSettings), keyEquivalent: "")
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Quit HoldPad", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @objc private func toggleEnabled() { store.settings.enabled.toggle() }

    @objc private func showSettings() {
        if window == nil {
            let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 780, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "HoldPad"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(store: store, controller: controller))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Without an Edit menu, ⌘C and ⌘V do not work in text fields.
    private func makeMainMenu() {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title)
            items.forEach { menu.addItem(withTitle: $0.0, action: $0.1, keyEquivalent: $0.2) }
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        add("HoldPad", [("Close Window", #selector(NSWindow.performClose), "w"), ("Quit HoldPad", #selector(NSApplication.terminate), "q")])
        add("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy), "c"),
                     ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a")])
        NSApp.mainMenu = main
    }
}

/// `HoldPad --diagnose [seconds]` prints what the app can see on this Mac, then live keys, touches
/// and what the default layout makes of them. It carries out no actions.
enum Diagnostics {
    static func run() -> Never {
        setvbuf(stdout, nil, _IOLBF, 0)
        let seconds = CommandLine.arguments.last.flatMap(Double.init) ?? 10
        let layout = PadLayout(name: "")
        let holdKeys = SettingsStore().settings.holdKeys
        var tracker = TouchTracker(), frames = 0, heldFrames = 0, lastKeys = ""

        func keys() -> String {
            func down(_ state: CGEventSourceStateID) -> String {
                [54, 55, 58, 61, 59, 62, 56, 60, 63].filter { CGEventSource.keyState(state, key: $0) }.map(String.init).joined(separator: ",")
            }
            return "keys session[\(down(.combinedSessionState))] hardware[\(down(.hidSystemState))] flags session "
                + String(CGEventSource.flagsState(.combinedSessionState).rawValue, radix: 16)
                + " hardware " + String(CGEventSource.flagsState(.hidSystemState).rawValue, radix: 16)
        }
        func report() {
            let now = keys()
            if now != lastKeys { lastKeys = now; print(now) }
        }
        let reader = TrackpadReader { _, touches in
            frames += 1
            report()
            let held = HoldKey.isHeld(holdKeys, flags: CGEventSource.flagsState(.combinedSessionState).rawValue)
            if held { heldFrames += 1 }
            if frames % 20 == 1, !touches.isEmpty {
                print("touch " + touches.map { String(format: "#%d %.2f,%.2f", $0.id, $0.x, $0.y) }.joined(separator: "  "))
            }
            for event in tracker.update(touches, held: held, time: ProcessInfo.processInfo.systemUptime, layout: layout) {
                if case .strokeChanged = event { continue }
                print("event \(event)".prefix(80))
            }
        }
        print("Trackpads: \(reader.trackpadCount)")
        print("Permission: \(AXIsProcessTrusted() ? "yes" : "no")")
        print("Volume: \(Volume.level.map { String(format: "%.2f", $0) } ?? "not available")")
        print("Brightness: \(Brightness.level.map { String(format: "%.2f", $0) } ?? "not available")")
        print("Hold \(holdKeys.map(\.title).joined(separator: " + ")) and touch the trackpad now…")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in report() }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
        timer.invalidate()
        print("Touch frames: \(frames), with the key held: \(heldFrames)")
        exit(0)
    }
}
