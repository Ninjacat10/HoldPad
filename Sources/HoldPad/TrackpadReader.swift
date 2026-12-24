import Foundation
import HoldPadCore
import IOKit

/// Reads raw touches through Apple's private MultitouchSupport framework. There is no public API
/// for touches outside an app's own windows, so this is loaded at run time and may be absent.
final class TrackpadReader {
    typealias Frame = (_ device: Int, _ touches: [Touch]) -> Void

    private typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
    private typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    private typealias Stop = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias Surface = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    private struct API {
        let createList: CreateList, register: Register, unregister: Register
        let start: Start, stop: Stop, surface: Surface

        init?() {
            let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
            guard let lib = dlopen(path, RTLD_NOW),
                  let list = dlsym(lib, "MTDeviceCreateList"),
                  let register = dlsym(lib, "MTRegisterContactFrameCallback"),
                  let unregister = dlsym(lib, "MTUnregisterContactFrameCallback"),
                  let start = dlsym(lib, "MTDeviceStart"),
                  let stop = dlsym(lib, "MTDeviceStop"),
                  let surface = dlsym(lib, "MTDeviceGetSensorSurfaceDimensions") else { return nil }
            createList = unsafeBitCast(list, to: CreateList.self)
            self.register = unsafeBitCast(register, to: Register.self)
            self.unregister = unsafeBitCast(unregister, to: Register.self)
            self.start = unsafeBitCast(start, to: Start.self)
            self.stop = unsafeBitCast(stop, to: Stop.self)
            self.surface = unsafeBitCast(surface, to: Surface.self)
        }
    }

    // The C callback cannot capture anything, so the one reader is reachable from here.
    private static weak var current: TrackpadReader?

    private let api = API()
    private var list: CFArray?
    private var devices: [UnsafeMutableRawPointer] = []
    private var port: IONotificationPortRef?
    private var restartPending = false
    private let onFrame: Frame

    var trackpadCount: Int { devices.count }

    /// `onFrame` is called on the main queue.
    init(onFrame: @escaping Frame) {
        self.onFrame = onFrame
        Self.current = self
        watchForDevices()
        restart()
    }

    /// Finds all trackpads again. Needed after sleep and when one is connected or removed.
    func restart() {
        guard let api else { return }
        for device in devices {
            api.unregister(device, Self.callback)
            _ = api.stop(device)
            onFrame(Int(bitPattern: device), [])
        }
        devices = []
        list = api.createList()?.takeRetainedValue()
        guard let list else { return }
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            // Hundredths of a millimeter. Leaves out the Magic Mouse and the Touch Bar.
            var width: Int32 = 0, height: Int32 = 0
            _ = api.surface(device, &width, &height)
            guard width >= 8000, height >= 5000 else { continue }
            api.register(device, Self.callback)
            _ = api.start(device, 0)
            devices.append(device)
        }
    }

    func restartSoon() {
        guard !restartPending else { return }
        restartPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.restartPending = false
            self?.restart()
        }
    }

    // Layout of the framework's touch record, found by the community: 96 bytes each.
    private enum Record {
        static let size = 96, id = 16, state = 20, x = 32, y = 36
        static let touching: ClosedRange<Int32> = 3...4
    }

    private static let callback: Callback = { device, data, count, _, _ in
        var touches: [Touch] = []
        if let data, count > 0 {
            for i in 0..<Int(count) {
                let r = data + i * Record.size
                guard Record.touching.contains(r.load(fromByteOffset: Record.state, as: Int32.self)) else { continue }
                touches.append(Touch(id: Int(r.load(fromByteOffset: Record.id, as: Int32.self)),
                                     x: Double(r.load(fromByteOffset: Record.x, as: Float.self)),
                                     y: Double(r.load(fromByteOffset: Record.y, as: Float.self))))
            }
        }
        let id = Int(bitPattern: device)
        DispatchQueue.main.async { TrackpadReader.current?.onFrame(id, touches) }
        return 0
    }

    private func watchForDevices() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let drain: IOServiceMatchingCallback = { _, iterator in
                while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
                TrackpadReader.current?.restartSoon()
            }
            IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), drain, nil, &iterator)
            // Emptying the iterator arms the notification.
            while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
        }
    }
}
