import Foundation

// MARK: Activation

public enum HoldKey: String, Codable, CaseIterable, Identifiable {
    case leftCommand, rightCommand, anyCommand
    case leftOption, rightOption, anyOption
    case leftControl, rightControl, anyControl
    case leftShift, rightShift, anyShift
    case fn

    public var id: String { rawValue }

    /// Device-dependent modifier bits (IOKit's NX_DEVICE… masks) that satisfy this key.
    var deviceBits: UInt64 {
        switch self {
        case .leftControl: return 0x1
        case .leftShift: return 0x2
        case .rightShift: return 0x4
        case .leftCommand: return 0x8
        case .rightCommand: return 0x10
        case .leftOption: return 0x20
        case .rightOption: return 0x40
        case .rightControl: return 0x2000
        case .anyCommand: return 0x18
        case .anyOption: return 0x60
        case .anyControl: return 0x2001
        case .anyShift: return 0x6
        case .fn: return 0x800000
        }
    }

    /// Side-independent CGEventFlags bit.
    var genericBit: UInt64 {
        switch self {
        case .leftCommand, .rightCommand, .anyCommand: return 0x100000
        case .leftOption, .rightOption, .anyOption: return 0x80000
        case .leftControl, .rightControl, .anyControl: return 0x40000
        case .leftShift, .rightShift, .anyShift: return 0x20000
        case .fn: return 0x800000
        }
    }

    public var title: String {
        switch self {
        case .leftCommand: return "Left ⌘"
        case .rightCommand: return "Right ⌘"
        case .anyCommand: return "Either ⌘"
        case .leftOption: return "Left ⌥"
        case .rightOption: return "Right ⌥"
        case .anyOption: return "Either ⌥"
        case .leftControl: return "Left ⌃"
        case .rightControl: return "Right ⌃"
        case .anyControl: return "Either ⌃"
        case .leftShift: return "Left ⇧"
        case .rightShift: return "Right ⇧"
        case .anyShift: return "Either ⇧"
        case .fn: return "fn"
        }
    }

    /// True when every key in the combination is down.
    public static func isHeld(_ keys: [HoldKey], flags: UInt64) -> Bool {
        !keys.isEmpty && keys.allSatisfy { flags & $0.deviceBits != 0 }
    }

    /// Weaker test that ignores sides. Used to notice a release we were never told about.
    public static func couldBeHeld(_ keys: [HoldKey], flags: UInt64) -> Bool {
        !keys.isEmpty && keys.allSatisfy { flags & $0.genericBit != 0 }
    }
}

// MARK: Actions

public enum ActionKind: String, Codable, CaseIterable {
    case none
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute
    case brightnessUp, brightnessDown, sleepDisplay, lockScreen
    case screenshotScreen, screenshotArea, screenshotTools
    case missionControl, appWindows, showDesktop, spotlight
    case copy, paste, cut, undo, redo, selectAll
    case newTab, closeTab, reopenTab, nextTab, previousTab, back, forward, reload
    case minimize, fullScreen, lastApp
    case openItem, openLink, shortcut, typeText, runShortcut

    public var title: String {
        switch self {
        case .none: return "Nothing"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .mute: return "Mute"
        case .brightnessUp: return "Brightness Up"
        case .brightnessDown: return "Brightness Down"
        case .sleepDisplay: return "Sleep Display"
        case .lockScreen: return "Lock Screen"
        case .screenshotScreen: return "Screenshot"
        case .screenshotArea: return "Screenshot Area"
        case .screenshotTools: return "Screenshot Tools"
        case .missionControl: return "Mission Control"
        case .appWindows: return "App Windows"
        case .showDesktop: return "Show Desktop"
        case .spotlight: return "Spotlight"
        case .copy: return "Copy"
        case .paste: return "Paste"
        case .cut: return "Cut"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .selectAll: return "Select All"
        case .newTab: return "New Tab"
        case .closeTab: return "Close Tab"
        case .reopenTab: return "Reopen Tab"
        case .nextTab: return "Next Tab"
        case .previousTab: return "Previous Tab"
        case .back: return "Back"
        case .forward: return "Forward"
        case .reload: return "Reload"
        case .minimize: return "Minimize Window"
        case .fullScreen: return "Full Screen"
        case .lastApp: return "Last App"
        case .openItem: return "Open App, File or Folder…"
        case .openLink: return "Open Link…"
        case .shortcut: return "Keyboard Shortcut…"
        case .typeText: return "Type Text…"
        case .runShortcut: return "Run Shortcut…"
        }
    }

    /// SF Symbol name.
    public var symbol: String {
        switch self {
        case .none: return "circle.dashed"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .volumeUp: return "speaker.wave.3.fill"
        case .volumeDown: return "speaker.wave.1.fill"
        case .mute: return "speaker.slash.fill"
        case .brightnessUp: return "sun.max.fill"
        case .brightnessDown: return "sun.min.fill"
        case .sleepDisplay: return "moon.fill"
        case .lockScreen: return "lock.fill"
        case .screenshotScreen: return "camera.fill"
        case .screenshotArea: return "rectangle.dashed"
        case .screenshotTools: return "camera.viewfinder"
        case .missionControl: return "rectangle.3.group"
        case .appWindows: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spotlight: return "magnifyingglass"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .selectAll: return "selection.pin.in.out"
        case .newTab: return "plus"
        case .closeTab: return "xmark"
        case .reopenTab: return "arrow.counterclockwise"
        case .nextTab: return "arrow.right.to.line"
        case .previousTab: return "arrow.left.to.line"
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .reload: return "arrow.clockwise"
        case .minimize: return "minus"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .lastApp: return "arrow.left.arrow.right"
        case .openItem: return "arrow.up.forward.app"
        case .openLink: return "link"
        case .shortcut: return "keyboard"
        case .typeText: return "text.cursor"
        case .runShortcut: return "square.stack.3d.up.fill"
        }
    }

    /// Whether macOS must allow HoldPad to press keys for this to work.
    public var needsPermission: Bool {
        switch self {
        case .none, .playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute, .brightnessUp, .brightnessDown,
             .sleepDisplay, .screenshotScreen, .screenshotArea, .screenshotTools, .missionControl, .appWindows, .showDesktop, .lastApp, .openItem, .openLink, .runShortcut: return false
        default: return true
        }
    }

    public static let groups: [(String, [ActionKind])] = [
        ("Media", [.playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute]),
        ("Screen", [.brightnessUp, .brightnessDown, .sleepDisplay, .lockScreen,
                    .screenshotScreen, .screenshotArea, .screenshotTools]),
        ("System", [.missionControl, .appWindows, .showDesktop, .spotlight]),
        ("Editing", [.copy, .paste, .cut, .undo, .redo, .selectAll]),
        ("Tabs & Windows", [.newTab, .closeTab, .reopenTab, .nextTab, .previousTab, .back, .forward,
                            .reload, .minimize, .fullScreen, .lastApp]),
        ("Custom", [.openItem, .openLink, .shortcut, .typeText, .runShortcut]),
    ]
}

public struct KeyCombo: Codable, Equatable {
    public var keyCode: UInt16
    /// Side-independent CGEventFlags bits.
    public var modifiers: UInt64
    public var label: String
    public init(keyCode: UInt16, modifiers: UInt64, label: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.label = label
    }
}

public struct Action: Codable, Equatable {
    public var kind: ActionKind
    /// Path, URL, text or Shortcuts name, depending on `kind`.
    public var value: String
    public var combo: KeyCombo?

    public init(_ kind: ActionKind, value: String = "", combo: KeyCombo? = nil) {
        self.kind = kind; self.value = value; self.combo = combo
    }

    public var title: String {
        switch kind {
        case .openItem where !value.isEmpty:
            return ((value as NSString).lastPathComponent as NSString).deletingPathExtension
        case .openLink where !value.isEmpty: return URL(string: value)?.host ?? value
        case .typeText where !value.isEmpty: return "“\(value.prefix(18))”"
        case .runShortcut where !value.isEmpty: return value
        case .shortcut: return combo?.label ?? kind.title
        default: return kind.title
        }
    }
}

// MARK: Layout

public enum PadEdge: String, Codable, CaseIterable { case left, right, bottom }

public enum SliderKind: String, Codable, CaseIterable {
    case off, volume, brightness, keyboardBrightness, scroll, zoom
    case apps, tabs, desktops, undoRedo, seek, custom

    public var title: String {
        switch self {
        case .off: return "Off (leave to macOS)"
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .keyboardBrightness: return "Keyboard Brightness"
        case .scroll: return "Scroll"
        case .zoom: return "Zoom"
        case .apps: return "Switch Apps"
        case .tabs: return "Switch Tabs"
        case .desktops: return "Switch Desktops"
        case .undoRedo: return "Undo / Redo"
        case .seek: return "Move Through Video"
        case .custom: return "Two Custom Actions"
        }
    }

    public var symbol: String {
        switch self {
        case .off: return "circle.slash"
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .keyboardBrightness: return "light.max"
        case .scroll: return "arrow.up.and.down"
        case .zoom: return "plus.magnifyingglass"
        case .apps: return "square.on.square"
        case .tabs: return "rectangle.stack"
        case .desktops: return "rectangle.split.3x1"
        case .undoRedo: return "arrow.uturn.backward"
        case .seek: return "arrow.left.and.right"
        case .custom: return "slider.vertical.3"
        }
    }

    /// Whether macOS must allow HoldPad to press keys for this to work.
    public var needsPermission: Bool {
        switch self {
        case .off, .volume, .brightness, .apps, .seek, .custom: return false
        default: return true
        }
    }

    /// Finger travel for one step, as a fraction of the pad.
    public var stepSize: Double {
        switch self {
        case .scroll: return 0.012
        case .volume, .brightness, .keyboardBrightness: return 0.04
        case .seek: return 0.05
        case .apps, .tabs, .desktops: return 0.14
        default: return 0.08
        }
    }
}

public struct SliderConfig: Codable, Equatable {
    /// How deep the zone is, as a share of the pad's width (left, right) or height (bottom).
    /// nil is the standard size, which is also what files from before 0.3 hold.
    public var size: Double?
    public var kind: SliderKind
    /// Run when sliding up / right, and down / left, if `kind` is `.custom`.
    public var increase: Action
    public var decrease: Action
    public init(_ kind: SliderKind, increase: Action = Action(.none), decrease: Action = Action(.none)) {
        self.kind = kind; self.increase = increase; self.decrease = decrease
    }
}

public struct ButtonConfig: Codable, Equatable, Identifiable {
    public var id: UUID
    public var action: Action
    /// Relative width; only used in rows of three or fewer.
    public var width: Double
    public init(_ action: Action, width: Double = 1) {
        id = UUID(); self.action = action; self.width = width
    }
}

public struct PadLayout: Codable, Equatable, Identifiable {
    public static let maxButtons = 8

    public var id: UUID
    public var name: String
    /// Apps this layout takes over in. Empty for the default layout.
    public var bundleIDs: [String]
    public var left: SliderConfig
    public var right: SliderConfig
    public var bottom: SliderConfig
    public var buttonsEnabled: Bool
    public var buttons: [ButtonConfig]
    public var drawingEnabled: Bool
    /// Shape id (UUID string) to action.
    public var shapeActions: [String: Action]

    public init(name: String, bundleIDs: [String] = [], left: SliderConfig = .init(.brightness),
                right: SliderConfig = .init(.volume), bottom: SliderConfig = .init(.off),
                buttons: [Action] = [.init(.previousTrack), .init(.playPause), .init(.nextTrack)],
                buttonsEnabled: Bool = true, drawingEnabled: Bool = true) {
        id = UUID(); self.name = name; self.bundleIDs = bundleIDs
        self.left = left; self.right = right; self.bottom = bottom
        self.buttons = buttons.map { ButtonConfig($0) }
        self.buttonsEnabled = buttonsEnabled
        self.drawingEnabled = drawingEnabled; shapeActions = [:]
    }

    public subscript(edge: PadEdge) -> SliderConfig {
        get { switch edge { case .left: return left; case .right: return right; case .bottom: return bottom } }
        set { switch edge { case .left: left = newValue; case .right: right = newValue; case .bottom: bottom = newValue } }
    }
}

// MARK: Settings

public enum IndicatorStyle: String, Codable, CaseIterable {
    case hidden, active, fullPad
    public var title: String {
        switch self {
        case .hidden: return "Nothing"
        case .active: return "Only what I'm using"
        case .fullPad: return "The whole pad"
        }
    }
}

public enum IndicatorPosition: String, Codable, CaseIterable {
    case bottom, pointer
    public var title: String { self == .bottom ? "Bottom of the screen" : "Beside the pointer" }
}

public struct PadSettings: Codable, Equatable {
    public var enabled = true
    public var holdKeys: [HoldKey] = [.rightCommand]
    public var indicator: IndicatorStyle = .active
    public var indicatorPosition: IndicatorPosition = .bottom
    public var haptics = true
    public var shapes: [PadShape] = []
    /// The first layout is the default one and always exists.
    public var layouts: [PadLayout] = [PadLayout(name: "Default")]

    public init() {}

    /// What a new user starts with.
    public static var firstRun: PadSettings {
        var settings = PadSettings()
        let notes = Action(.openItem, value: "/System/Applications/Notes.app")
        settings.shapes = PadShape.starters
        settings.layouts = [PadLayout(name: "Default", bottom: .init(.seek), buttons: [
            notes, .init(.screenshotScreen), .init(.showDesktop),
            .init(.previousTrack), .init(.playPause), .init(.nextTrack), .init(.mute),
        ])]
        for (shape, action) in zip(settings.shapes, [Action(.missionControl), Action(.screenshotArea), notes]) {
            settings.layouts[0].shapeActions[shape.id.uuidString] = action
        }
        return settings
    }

    public func layout(for bundleID: String?) -> PadLayout {
        if let bundleID, let match = layouts.dropFirst().first(where: { $0.bundleIDs.contains(bundleID) }) {
            return match
        }
        return layouts.first ?? PadLayout(name: "Default")
    }

    /// Fixes up anything a hand-edited or damaged file could get wrong.
    public mutating func repair() {
        if layouts.isEmpty { layouts = [PadLayout(name: "Default")] }
        layouts[0].bundleIDs = []
        if holdKeys.isEmpty { holdKeys = [.rightCommand] }
        for i in layouts.indices {
            for edge in PadEdge.allCases {
                guard let size = layouts[i][edge].size else { continue }
                let range = PadGeometry.sizes(edge)
                layouts[i][edge].size = size.isFinite ? min(max(size, range.lowerBound), range.upperBound) : nil
            }
            layouts[i].buttons = Array(layouts[i].buttons.prefix(PadLayout.maxButtons))
            for j in layouts[i].buttons.indices {
                let w = layouts[i].buttons[j].width
                layouts[i].buttons[j].width = w.isFinite ? min(max(w, 0.5), 3) : 1
            }
        }
    }
}

/// What gets written when a layout is exported: the layout plus the shapes it uses.
public struct LayoutFile: Codable {
    public var format = "holdpad-layout"
    public var version = 1
    public var layout: PadLayout
    public var shapes: [PadShape]

    public init(layout: PadLayout, allShapes: [PadShape]) {
        self.layout = layout
        shapes = allShapes.filter { layout.shapeActions[$0.id.uuidString] != nil }
    }

    /// Adds the layout under a fresh id. Apps already claimed by another layout are dropped.
    public func merge(into settings: inout PadSettings) {
        var new = layout
        new.id = UUID()
        let taken = Set(settings.layouts.flatMap(\.bundleIDs))
        new.bundleIDs.removeAll { taken.contains($0) }
        for shape in shapes where !settings.shapes.contains(where: { $0.id == shape.id }) {
            settings.shapes.append(shape)
        }
        settings.layouts.append(new)
        settings.repair()
    }
}
