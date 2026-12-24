import AppKit
import HoldPadCore

/// Connects the trackpad, the activation key and the pointer to the actions.
final class PadController: ObservableObject {
    @Published private(set) var hasPermission = AXIsProcessTrusted()
    @Published private(set) var trackpadCount = 0

    /// While set, drawings go here and nothing else on the pad is active. Used to teach shapes.
    var captureStroke: (([PadPoint]) -> Void)?

    private let store: SettingsStore
    private let runner = ActionRunner()
    private let indicator = Indicator()
    private var reader: TrackpadReader?
    private var trackers: [Int: TouchTracker] = [:]
    private var tap: CFMachPort?
    private var held = false
    private var frozenAt: CGPoint?
    private var swallowNextUp: Set<Int64> = []
    /// Steps since the current slide began.
    private var travel = 0
    private var showPad: DispatchWorkItem?
    private var timer: Timer?

    init(store: SettingsStore) {
        self.store = store
        runner.nothingPlaying = { [weak self] in
            guard let self else { return }
            self.indicator.showMessage("Nothing is playing", symbol: "play.slash", position: self.store.settings.indicatorPosition)
            self.indicator.finish(style: self.store.settings.indicator)
        }
        reader = TrackpadReader { [weak self] device, touches in self?.frame(device, touches) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.setHeld(false)
            self?.reader?.restartSoon()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    /// Always gives the pointer back.
    func shutDown() { setHeld(false) }

    func askForPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private func refresh() {
        let trusted = AXIsProcessTrusted()
        if trusted != hasPermission { hasPermission = trusted }
        let count = reader?.trackpadCount ?? 0
        if count != trackpadCount { trackpadCount = count }
        if trusted, tap == nil { startTap() }
        if !trusted, let tap {
            CFMachPortInvalidate(tap)
            self.tap = nil
            setHeld(false)
        }
    }

    private var layout: PadLayout {
        if captureStroke != nil {
            var blank = PadLayout(name: "", left: .init(.off), right: .init(.off), buttons: [])
            blank.drawingEnabled = true
            return blank
        }
        return store.settings.layout(for: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
    }

    // MARK: Activation key

    private func setHeld(_ now: Bool) {
        guard now != held else { return }
        held = now
        showPad?.cancel()
        if now {
            guard store.settings.indicator == .fullPad else { return }
            // Waits a moment, so ordinary keyboard shortcuts do not flash the pad.
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.held else { return }
                self.indicator.showPad(self.layout, position: self.store.settings.indicatorPosition)
            }
            showPad = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        } else {
            for id in trackers.keys { trackers[id]?.release() }
            updatePointer()
            indicator.hide()
        }
    }

    // MARK: Touches

    private func frame(_ device: Int, _ touches: [Touch]) {
        if tap == nil {
            // Without permission nobody tells us about key presses, but we may ask.
            // Flags, not key codes: macOS reports right ⌘ under the left one's code here.
            let flags = CGEventSource.flagsState(.combinedSessionState).rawValue
            setHeld(store.settings.enabled && HoldKey.isHeld(store.settings.holdKeys, flags: flags))
        } else if held, !HoldKey.couldBeHeld(store.settings.holdKeys, flags: CGEventSource.flagsState(.combinedSessionState).rawValue) {
            setHeld(false)
        }
        var tracker = trackers[device] ?? TouchTracker()
        let layout = self.layout
        let events = tracker.update(touches, held: held, time: ProcessInfo.processInfo.systemUptime, layout: layout)
        trackers[device] = tracker
        updatePointer()
        events.forEach { handle($0, layout) }
    }

    private func handle(_ event: PadEvent, _ layout: PadLayout) {
        let settings = store.settings
        let style = settings.indicator, position = settings.indicatorPosition
        switch event {
        case .sliderBegan(let edge) where layout[edge].kind.needsPermission && !hasPermission:
            indicator.showMessage("\(layout[edge].kind.title) needs permission", position: position)
        case .sliderStep(let edge, _) where layout[edge].kind.needsPermission && !hasPermission: break
        case .sliderBegan(let edge):
            travel = 0
            runner.beginSlider(layout[edge])
            indicator.showSlider(layout, edge, level: runner.level(of: layout[edge]), travel: 0, style: style, position: position)
        case .sliderStep(let edge, let steps):
            if layout[edge].kind == .custom {
                let action = steps > 0 ? layout[edge].increase : layout[edge].decrease
                guard perform(action, position) else { return }
                if abs(steps) > 1 { runner.step(layout[edge], by: steps - steps.signum()) }
            } else {
                runner.step(layout[edge], by: steps)
            }
            travel += steps
            tick()
            indicator.showSlider(layout, edge, level: runner.level(of: layout[edge]), travel: travel, style: style, position: position)
        case .buttonTouched(let i):
            tick()
            indicator.showButton(layout, i, style: style, position: position)
        case .buttonLeft:
            indicator.finish(style: style)
        case .buttonPressed(let i):
            guard layout.buttons.indices.contains(i), layout.buttons[i].action.kind != .none else { return }
            let action = layout.buttons[i].action
            if perform(action, position) { indicator.showResult(action, style: style, position: position) }
        case .strokeChanged(let points):
            indicator.showStroke(layout, points, style: style, position: position)
        case .strokeEnded(let points):
            if let captureStroke { captureStroke(points); return }
            let candidates = settings.shapes.filter { layout.shapeActions[$0.id.uuidString].map { $0.kind != .none } ?? false }
            guard let shape = ShapeMatcher.match(points, in: candidates),
                  let action = layout.shapeActions[shape.id.uuidString] else { return }
            tick()
            if perform(action, position) { indicator.showResult(action, shape: shape, style: style, position: position) }
        case .ended:
            indicator.finish(style: held ? style : .hidden)
        }
    }

    @discardableResult
    private func perform(_ action: Action, _ position: IndicatorPosition) -> Bool {
        let done = runner.run(action)
        if !done { indicator.showMessage("\(action.title) needs permission", position: position) }
        return done
    }

    private func tick() {
        guard store.settings.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    // MARK: Pointer

    /// Holds the pointer still exactly while one of our touches is down.
    private func updatePointer() {
        let owned = trackers.values.contains { $0.ownsTouch }
        if owned, frozenAt == nil {
            frozenAt = CGEvent(source: nil)?.location
            CGAssociateMouseAndMouseCursorPosition(0)
        } else if !owned, frozenAt != nil {
            frozenAt = nil
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    private func startTap() {
        let types: [CGEventType] = [.flagsChanged, .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .rightMouseDown, .rightMouseUp, .rightMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let controller = Unmanaged<PadController>.fromOpaque(context).takeUnretainedValue()
            return controller.filter(type, event) ? Unmanaged.passUnretained(event) : nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    /// Returns false to hide the event from every app.
    private func filter(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            setHeld(false)
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        case .flagsChanged:
            guard event.getIntegerValueField(.eventSourceUserData) != Keys.marker else { return true }
            setHeld(store.settings.enabled && HoldKey.isHeld(store.settings.holdKeys, flags: event.flags.rawValue))
            return true
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged:
            guard let frozenAt else { return true }
            if hypot(event.location.x - frozenAt.x, event.location.y - frozenAt.y) > 1 { CGWarpMouseCursorPosition(frozenAt) }
            return false
        case .leftMouseDown, .rightMouseDown:
            return mouseDown(event)
        case .leftMouseUp, .rightMouseUp:
            return swallowNextUp.remove(event.getIntegerValueField(.mouseEventButtonNumber)) == nil
        default:
            return true
        }
    }

    private func mouseDown(_ event: CGEvent) -> Bool {
        let layout = self.layout
        var swallow = false
        for id in trackers.keys {
            guard let result = trackers[id]?.click(time: ProcessInfo.processInfo.systemUptime) else { continue }
            swallow = swallow || result.swallow
            result.events.forEach { handle($0, layout) }
        }
        updatePointer()
        if swallow { swallowNextUp.insert(event.getIntegerValueField(.mouseEventButtonNumber)) }
        return !swallow
    }
}
