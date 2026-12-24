import AppKit
import AudioToolbox
import CoreAudio

/// Volume and mute of the current output device.
enum Volume {
    private static var device: AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    /// nil when the device has no volume of its own, as with many HDMI displays.
    static var level: Double? {
        get {
            guard let device else { return nil }
            var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            var value = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
            return AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value) == noErr ? Double(value) : nil
        }
        set {
            guard let device, let newValue else { return }
            var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            var value = Float32(min(max(newValue, 0), 1))
            AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
            if value > 0 { setMuted(false) }
        }
    }

    static func toggleMute() {
        guard let device else { return }
        var a = address(kAudioDevicePropertyMute)
        var value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value) == noErr else { return }
        setMuted(value == 0)
    }

    private static func setMuted(_ muted: Bool) {
        guard let device else { return }
        var a = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &a) else { return }
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}

/// Controls whatever is playing, in any app, through the private MediaRemote framework. Unlike
/// pressing media keys, this needs no permission. Used from the main thread only.
enum Playback {
    static let skipSeconds = 10.0

    private enum Command: UInt32 { case toggle = 2, next = 4, previous = 5, skipForward = 17, skipBack = 18, jump = 24 }

    private struct Player {
        /// nil if the player does not say, as with live streams.
        var position: Double?
        var duration: Double?
        var rate: Double
        var commands: Set<UInt32>
        var readAt: Double
        func can(_ command: Command) -> Bool { commands.contains(command.rawValue) }
    }

    private typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
    private typealias Jump = @convention(c) (Double) -> Void
    private static let library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)
    private static let sender = library.flatMap { dlsym($0, "MRMediaRemoteSendCommand") }.map { unsafeBitCast($0, to: Send.self) }
    private static let jumper = library.flatMap { dlsym($0, "MRMediaRemoteSetElapsedTime") }.map { unsafeBitCast($0, to: Jump.self) }

    static func toggle() {
        lastJump = nil
        if sender == nil { Keys.press(.play) } else { send(.toggle) }
    }

    /// Goes to another track or, in a player that has none, skips 10 seconds.
    static func change(forward: Bool, failed: @escaping () -> Void) {
        lastJump = nil
        let command = forward ? Command.next : .previous
        read { player in
            // Players also accept commands they ignore, so go by what they say they support.
            if player.map({ $0.can(command) }) ?? true { send(command) } else { skip(forward ? skipSeconds : -skipSeconds, failed: failed) }
        }
    }

    // MARK: Moving through

    private static var pending = 0.0, reading = false
    /// Players report a jump late, so quick steps build on our own last one.
    private static var lastJump: Player?

    static func skip(_ seconds: Double, failed: @escaping () -> Void) {
        if let last = lastJump, now - last.readAt < 1.5 { move(last, by: seconds, failed: failed); return }
        pending += seconds
        guard !reading else { return }
        reading = true
        read { player in
            let total = pending
            pending = 0
            reading = false
            move(player, by: total, failed: failed)
        }
    }

    private static func move(_ player: Player?, by seconds: Double, failed: () -> Void) {
        if var player, let position = player.position, player.can(.jump), let jumper {
            let end = player.duration.map { max($0 - 1, 0) } ?? .infinity
            let target = min(max(position + (now - player.readAt) * player.rate + seconds, 0), end)
            jumper(target)
            player.position = target
            player.readAt = now
            lastJump = player
        } else if let player, player.can(seconds > 0 ? .skipForward : .skipBack) {
            send(seconds > 0 ? .skipForward : .skipBack, ["kMRMediaRemoteOptionSkipInterval": abs(seconds)] as CFDictionary)
        } else if AXIsProcessTrusted() {
            for _ in 0..<max(1, min(Int(abs(seconds) / 5), 10)) { Keys.press(seconds > 0 ? 124 : 123, .maskSecondaryFn) }
        } else {
            failed()
        }
    }

    // MARK: Talking to macOS

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    private static func send(_ command: Command, _ options: CFDictionary? = nil) { _ = sender?(command.rawValue, options) }

    /// Since macOS 15.4 only Apple's own programs may read what is playing, so this asks osascript,
    /// which is one. It reads the position, length and speed, not what is playing.
    private static let script = """
        ObjC.import("Foundation");
        $.NSBundle.bundleWithPath("/System/Library/PrivateFrameworks/MediaRemote.framework/").load;
        const request = $.NSClassFromString("MRNowPlayingRequest"), info = request.localNowPlayingItem.nowPlayingInfo;
        const raw = key => info.valueForKey("kMRMediaRemoteNowPlayingInfo" + key), value = key => ObjC.deepUnwrap(raw(key));
        const list = request.localSupportedCommands, commands = [];
        for (let i = 0; i < list.count; i++) { const c = list.objectAtIndex(i); if (c.isEnabled) commands.push(Number(c.command)); }
        const elapsed = value("ElapsedTime"), rate = value("PlaybackRate") || 0;
        let age = 0;
        try { age = Math.max(0, -raw("Timestamp").timeIntervalSinceNow); } catch (e) {}
        JSON.stringify({ position: elapsed == null ? null : elapsed + age * rate, duration: value("Duration"), rate, commands });
        """

    /// Takes about 50 ms. Gives nil when nothing is playing.
    private static func read(_ done: @escaping (Player?) -> Void) {
        DispatchQueue.global(qos: .userInteractive).async {
            let process = Process(), output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", "-e", script]
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            var player: Player?
            if (try? process.run()) != nil {
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if process.isRunning { process.terminate() } }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let commands = (reply["commands"] as? [NSNumber] ?? []).map(\.uint32Value)
                    let duration = reply["duration"] as? Double
                    player = Player(position: reply["position"] as? Double, duration: duration.flatMap { $0 > 0 ? $0 : nil },
                                    rate: reply["rate"] as? Double ?? 0, commands: Set(commands), readAt: now)
                }
            }
            DispatchQueue.main.async { done(player) }
        }
    }
}

/// Brightness of the main display, through the private DisplayServices framework.
enum Brightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getter = library.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) }
    private static let setter = library.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) }

    /// nil when macOS cannot control the display's brightness.
    static var level: Double? {
        get {
            var value: Float = 0
            guard let getter, getter(CGMainDisplayID(), &value) == 0 else { return nil }
            return Double(value)
        }
        set {
            guard let newValue else { return }
            _ = setter?(CGMainDisplayID(), Float(min(max(newValue, 0), 1)))
        }
    }
}

/// Sends key presses and scrolling.
enum Keys {
    /// Marks our own events, so the event tap lets them through.
    static let marker: Int64 = 0x484F_4C44

    // A private source keeps the physically held activation key out of what we send.
    private static let source: CGEventSource? = {
        let source = CGEventSource(stateID: .privateState)
        source?.userData = marker
        return source
    }()

    static func press(_ code: UInt16, _ flags: CGEventFlags = []) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    static func type(_ text: String) {
        // One event carries up to 20 UTF-16 units; whole characters are never split.
        var chunk: [UniChar] = []
        func flush() {
            guard !chunk.isEmpty else { return }
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                event?.post(tap: .cghidEventTap)
            }
            chunk = []
        }
        for character in text {
            let units = Array(String(character).utf16)
            if chunk.count + units.count > 20 { flush() }
            chunk += units
        }
        flush()
    }

    static func scroll(_ pixels: Int32) {
        let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: pixels, wheel2: 0, wheel3: 0)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
    }

    /// The special keys in the function row (IOKit's NX_KEYTYPE_… codes).
    enum Media: Int {
        case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
        case play = 16, next = 17, previous = 18, keyboardUp = 21, keyboardDown = 22
    }

    static func press(_ key: Media) {
        for state in [0xA, 0xB] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: key.rawValue << 16 | state << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
