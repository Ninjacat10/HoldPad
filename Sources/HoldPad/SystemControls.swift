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

/// Playback control through the private MediaRemote framework, for when we may not press media keys.
enum Playback: UInt32 {
    case toggle = 2, next = 4, previous = 5

    private typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
    private static let send = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)
        .flatMap { dlsym($0, "MRMediaRemoteSendCommand") }.map { unsafeBitCast($0, to: Send.self) }

    func perform() { _ = Self.send?(rawValue, nil) }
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
