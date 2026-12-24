import AppKit
import HoldPadCore

/// Carries out actions and slider steps.
final class ActionRunner {
    /// Called when there is nothing playing to move through.
    var nothingPlaying: () -> Void = {}
    /// Most recently used first.
    private var recentApps: [NSRunningApplication] = []
    private var switcher: (apps: [NSRunningApplication], index: Int) = ([], 0)
    private var observer: NSObjectProtocol?

    init() {
        if let front = NSWorkspace.shared.frontmostApplication { recentApps = [front] }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self.recentApps.removeAll { $0 == app || $0.isTerminated }
            self.recentApps.insert(app, at: 0)
        }
    }

    // MARK: Actions

    /// Returns false if macOS has not allowed what the action needs.
    @discardableResult
    func run(_ action: Action) -> Bool {
        if !AXIsProcessTrusted() {
            if action.kind.needsPermission { return false }
            if runWithoutKeys(action.kind) { return true }
        }
        perform(action)
        return true
    }

    /// Does what a media key would, without pressing one.
    private func runWithoutKeys(_ kind: ActionKind) -> Bool {
        switch kind {
        case .volumeUp: Volume.level = Volume.level.map { $0 + 0.0625 }
        case .volumeDown: Volume.level = Volume.level.map { $0 - 0.0625 }
        case .mute: Volume.toggleMute()
        case .brightnessUp: Brightness.level = Brightness.level.map { $0 + 0.0625 }
        case .brightnessDown: Brightness.level = Brightness.level.map { $0 - 0.0625 }
        // The Screenshot app's own toolbar, where the person takes the picture.
        case .screenshotScreen, .screenshotArea, .screenshotTools:
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"))
        default: return false
        }
        return true
    }

    private func perform(_ action: Action) {
        switch action.kind {
        case .none: break
        case .playPause: Playback.toggle()
        case .nextTrack: Playback.change(forward: true, failed: nothingPlaying)
        case .previousTrack: Playback.change(forward: false, failed: nothingPlaying)
        case .volumeUp: Keys.press(.volumeUp)
        case .volumeDown: Keys.press(.volumeDown)
        case .mute: Keys.press(.mute)
        case .brightnessUp: Keys.press(.brightnessUp)
        case .brightnessDown: Keys.press(.brightnessDown)
        case .sleepDisplay: launch("/usr/bin/pmset", ["displaysleepnow"])
        case .lockScreen: Keys.press(12, [.maskControl, .maskCommand])
        case .screenshotScreen: Keys.press(20, [.maskShift, .maskCommand])
        case .screenshotArea: Keys.press(21, [.maskShift, .maskCommand])
        case .screenshotTools: Keys.press(23, [.maskShift, .maskCommand])
        case .missionControl: missionControl([])
        case .showDesktop: missionControl(["1"])
        case .appWindows: missionControl(["2"])
        case .spotlight: Keys.press(49, .maskCommand)
        case .copy: Keys.press(8, .maskCommand)
        case .paste: Keys.press(9, .maskCommand)
        case .cut: Keys.press(7, .maskCommand)
        case .undo: Keys.press(6, .maskCommand)
        case .redo: Keys.press(6, [.maskCommand, .maskShift])
        case .selectAll: Keys.press(0, .maskCommand)
        case .newTab: Keys.press(17, .maskCommand)
        case .closeTab: Keys.press(13, .maskCommand)
        case .reopenTab: Keys.press(17, [.maskCommand, .maskShift])
        case .nextTab: Keys.press(48, .maskControl)
        case .previousTab: Keys.press(48, [.maskControl, .maskShift])
        case .back: Keys.press(33, .maskCommand)
        case .forward: Keys.press(30, .maskCommand)
        case .reload: Keys.press(15, .maskCommand)
        case .minimize: Keys.press(46, .maskCommand)
        case .fullScreen: Keys.press(3, [.maskControl, .maskCommand])
        case .lastApp:
            if let app = openApps().dropFirst().first { bringForward(app) }
        case .openItem:
            if !action.value.isEmpty { NSWorkspace.shared.open(URL(fileURLWithPath: action.value)) }
        case .openLink:
            if let url = URL(string: action.value.contains(":") ? action.value : "https://" + action.value) {
                NSWorkspace.shared.open(url)
            }
        case .shortcut:
            if let combo = action.combo { Keys.press(combo.keyCode, CGEventFlags(rawValue: combo.modifiers)) }
        case .typeText: Keys.type(action.value)
        case .runShortcut:
            if !action.value.isEmpty { launch("/usr/bin/shortcuts", ["run", action.value]) }
        }
    }

    private func missionControl(_ arguments: [String]) {
        launch("/System/Applications/Mission Control.app/Contents/MacOS/Mission Control", arguments)
    }

    private func launch(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        do { try process.run() } catch { NSLog("HoldPad: could not run %@: %@", path, error.localizedDescription) }
    }

    // MARK: Sliders

    /// How far one step of the video slider goes.
    static let seekSeconds = 5.0

    func beginSlider(_ slider: SliderConfig) {
        if slider.kind == .apps { switcher = (openApps(), 0) }
    }

    /// The slider's level from 0 to 1, for kinds that have one.
    func level(of slider: SliderConfig) -> Double? {
        switch slider.kind {
        case .volume: return Volume.level
        case .brightness: return Brightness.level
        default: return nil
        }
    }

    func step(_ slider: SliderConfig, by steps: Int) {
        let up = steps > 0
        switch slider.kind {
        case .off: return
        case .volume:
            if let level = Volume.level { Volume.level = level + Double(steps) * 0.05; return }
        case .brightness:
            if let level = Brightness.level { Brightness.level = level + Double(steps) * 0.05; return }
        case .scroll:
            Keys.scroll(Int32(steps * 14))
            return
        case .seek:
            Playback.skip(Double(steps) * Self.seekSeconds, failed: nothingPlaying)
            return
        case .apps:
            guard switcher.apps.count > 1 else { return }
            let count = switcher.apps.count
            switcher.index = ((switcher.index + steps) % count + count) % count
            bringForward(switcher.apps[switcher.index])
            return
        default: break
        }
        for _ in 0..<min(abs(steps), 10) {
            switch slider.kind {
            case .volume: Keys.press(up ? .volumeUp : .volumeDown)
            case .brightness: Keys.press(up ? .brightnessUp : .brightnessDown)
            case .keyboardBrightness: Keys.press(up ? .keyboardUp : .keyboardDown)
            case .zoom: Keys.press(up ? 24 : 27, .maskCommand)
            case .tabs: run(Action(up ? .nextTab : .previousTab))
            // Arrow keys always carry the fn flag; the system shortcut is not recognized without it.
            case .desktops: Keys.press(up ? 124 : 123, [.maskControl, .maskSecondaryFn])
            case .undoRedo: run(Action(up ? .redo : .undo))
            case .custom: run(up ? slider.increase : slider.decrease)
            case .off, .scroll, .seek, .apps: break
            }
        }
    }

    // MARK: Apps

    private func openApps() -> [NSRunningApplication] {
        let regular = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        let recent = recentApps.filter { regular.contains($0) }
        return recent + regular.filter { !recent.contains($0) }
    }

    private func bringForward(_ app: NSRunningApplication) {
        // activate() is ignored when a background app calls it; opening the app is not.
        guard let url = app.bundleURL else { app.activate(); return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}
