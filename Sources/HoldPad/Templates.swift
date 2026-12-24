import HoldPadCore

/// Starting points offered by the "+" menu in Layouts.
enum Templates {
    private static func key(_ code: UInt16, _ modifiers: UInt64, _ label: String) -> Action {
        Action(.shortcut, combo: KeyCombo(keyCode: code, modifiers: modifiers, label: label))
    }
    private static let command: UInt64 = 0x100000, shift: UInt64 = 0x20000

    static let all: [PadLayout] = [
        PadLayout(name: "Browser", bundleIDs: ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "company.thebrowser.Browser", "com.microsoft.edgemac", "com.brave.Browser"],
               left: .init(.tabs), right: .init(.scroll),
               buttons: [.init(.back), .init(.forward), .init(.reload), .init(.newTab), .init(.closeTab), .init(.reopenTab)]),
        PadLayout(name: "Code Editor", bundleIDs: ["com.apple.dt.Xcode", "com.microsoft.VSCode"],
               left: .init(.undoRedo), right: .init(.scroll),
               buttons: [key(1, command, "⌘S"), key(3, command | shift, "⇧⌘F"), .init(.previousTab), .init(.nextTab)]),
        PadLayout(name: "Terminal", bundleIDs: ["com.apple.Terminal", "com.googlecode.iterm2"],
               left: .init(.tabs), right: .init(.zoom),
               buttons: [key(8, 0x40000, "⌃C"), key(40, command, "⌘K"), .init(.newTab)]),
        PadLayout(name: "Finder", bundleIDs: ["com.apple.finder"],
               left: .init(.tabs), right: .init(.scroll),
               buttons: [.init(.back), .init(.forward), key(45, command | shift, "⇧⌘N"), .init(.newTab)]),
        PadLayout(name: "Music", bundleIDs: ["com.apple.Music", "com.spotify.client"],
               left: .init(.brightness), right: .init(.volume), bottom: .init(.seek)),
        PadLayout(name: "Writing", bundleIDs: ["com.apple.Notes", "com.apple.iWork.Pages", "com.microsoft.Word"],
               left: .init(.undoRedo), right: .init(.scroll),
               buttons: [key(11, command, "⌘B"), key(34, command, "⌘I"), key(32, command, "⌘U"), .init(.copy), .init(.paste)]),
        PadLayout(name: "Slides", bundleIDs: ["com.apple.iWork.Keynote", "com.microsoft.Powerpoint"],
               left: .init(.brightness), right: .init(.volume),
               buttons: [key(123, 0x800000, "←"), key(124, 0x800000, "→")]),
        PadLayout(name: "Design", bundleIDs: ["com.figma.Desktop"],
               left: .init(.undoRedo), right: .init(.zoom),
               buttons: [.init(.copy), .init(.paste), key(2, command, "⌘D"), key(5, command, "⌘G")]),
        PadLayout(name: "Screenshots", buttons: [.init(.screenshotScreen), .init(.screenshotArea), .init(.screenshotTools)]),
        PadLayout(name: "Window Control", left: .init(.apps), right: .init(.desktops),
               buttons: [.init(.missionControl), .init(.appWindows), .init(.showDesktop), .init(.fullScreen)]),
        PadLayout(name: "Sliders Only", buttons: [], buttonsEnabled: false, drawingEnabled: false),
    ]
}
