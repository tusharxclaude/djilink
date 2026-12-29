import Foundation
import IOKit.hid

public enum DJI {
    public static let vendorID = 0x2ca3
    public static let productID = 0x4011
    public static let volumeUpPage: UInt32 = 0x0C
    public static let volumeUpUsage: UInt32 = 0xE9
}

public enum ConnectionState: Equatable, Sendable {
    case disconnected, connected, inUseByAnotherProcess, notPermitted
    case failed(IOReturn)

    /// One state for all of the receiver's HID interfaces. A nil result is an interface that is
    /// present but deliberately not opened. Any failure wins over a success.
    public static func combining(_ results: [IOReturn?]) -> ConnectionState {
        if results.isEmpty { return .disconnected }
        let errors = results.compactMap { $0 }.filter { $0 != kIOReturnSuccess }
        if errors.contains(kIOReturnExclusiveAccess) { return .inUseByAnotherProcess }
        if errors.contains(kIOReturnNotPermitted) { return .notPermitted }
        if let code = errors.first { return .failed(code) }
        return .connected
    }
}

public struct HIDEvent: Sendable {
    public let usagePage: UInt32
    public let usage: UInt32
    public let value: Int
    /// Mach absolute time.
    public let timestamp: UInt64

    public var isLinkPress: Bool { usagePage == DJI.volumeUpPage && usage == DJI.volumeUpUsage && value == 1 }
}

/// Watches for the receiver and opens each of its HID interfaces itself, so that open failures surface.
/// Everything runs on the main run loop.
@MainActor public final class HIDListener {
    public var onState: (ConnectionState) -> Void = { _ in }
    public var onEvent: (HIDEvent) -> Void = { _ in }
    /// Called once per attempt to open an interface.
    public var onOpen: (IOReturn) -> Void = { _ in }
    /// Called when an interface appears.
    public var onDevice: (IOHIDDevice) -> Void = { _ in }

    public private(set) var state = ConnectionState.disconnected

    /// When false, interfaces are released (Link changes the volume again) but still watched.
    public var opensDevices: Bool {
        didSet {
            guard opensDevices != oldValue else { return }
            for id in devices.keys { opensDevices ? open(id) : close(id) }
            publish()
        }
    }

    private struct Interface {
        let device: IOHIDDevice
        var result: IOReturn?
    }

    private let productID: Int
    private let seize: Bool
    private var manager: IOHIDManager?
    private var devices: [UInt64: Interface] = [:]
    /// Keeps `self` alive while C callbacks hold a pointer to it.
    private var context: UnsafeMutableRawPointer?

    public init(productID: Int = DJI.productID, seize: Bool = true, opensDevices: Bool = true) {
        self.productID = productID
        self.seize = seize
        self.opensDevices = opensDevices
    }

    public func start() {
        guard manager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager
        let context = Unmanaged.passRetained(self).toOpaque()
        self.context = context
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: DJI.vendorID, kIOHIDProductIDKey: productID] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            let listener = Unmanaged<HIDListener>.fromOpaque(context).takeUnretainedValue()
            let service = IOHIDDeviceGetService(device)
            MainActor.assumeIsolated { listener.added(service) }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            let listener = Unmanaged<HIDListener>.fromOpaque(context).takeUnretainedValue()
            let id = HIDListener.registryID(IOHIDDeviceGetService(device))
            MainActor.assumeIsolated { listener.removed(id) }
        }, context)
        // The manager is never opened: that would open devices without reporting each failure.
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    public func stop() {
        guard let manager, let context else { return }
        IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        devices.keys.forEach(close)
        devices = [:]
        self.manager = nil
        self.context = nil
        publish()
        Unmanaged<HIDListener>.fromOpaque(context).release()
    }

    /// Tries again to open interfaces that failed.
    public func retry() {
        guard opensDevices else { return }
        for (id, interface) in devices where interface.result != kIOReturnSuccess { open(id) }
        publish()
    }

    private nonisolated static func registryID(_ service: io_service_t) -> UInt64 {
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(service, &id)
        return id
    }

    private func added(_ service: io_service_t) {
        let id = Self.registryID(service)
        // Our own device object, so the manager's scheduling of its copy never doubles our callbacks.
        guard devices[id] == nil, let device = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { return }
        devices[id] = Interface(device: device)
        onDevice(device)
        if opensDevices { open(id) }
        publish()
    }

    private func removed(_ id: UInt64) {
        guard devices[id] != nil else { return }
        close(id)
        devices[id] = nil
        publish()
    }

    private func open(_ id: UInt64) {
        guard var interface = devices[id], let context, interface.result != kIOReturnSuccess else { return }
        let options = IOOptionBits(seize ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone)
        let result = IOHIDDeviceOpen(interface.device, options)
        interface.result = result
        devices[id] = interface
        if result == kIOReturnSuccess {
            IOHIDDeviceRegisterInputValueCallback(interface.device, { context, _, _, value in
                guard let context else { return }
                let listener = Unmanaged<HIDListener>.fromOpaque(context).takeUnretainedValue()
                let element = IOHIDValueGetElement(value)
                // Long values (vendor reports) have no meaningful integer form.
                let event = HIDEvent(usagePage: IOHIDElementGetUsagePage(element), usage: IOHIDElementGetUsage(element),
                                     value: IOHIDValueGetLength(value) <= 8 ? IOHIDValueGetIntegerValue(value) : 0,
                                     timestamp: IOHIDValueGetTimeStamp(value))
                MainActor.assumeIsolated { listener.onEvent(event) }
            }, context)
            IOHIDDeviceScheduleWithRunLoop(interface.device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        }
        onOpen(result)
    }

    private func close(_ id: UInt64) {
        guard let interface = devices[id] else { return }
        if interface.result == kIOReturnSuccess {
            IOHIDDeviceRegisterInputValueCallback(interface.device, nil, nil)
            IOHIDDeviceUnscheduleFromRunLoop(interface.device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDDeviceClose(interface.device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        devices[id]?.result = nil
    }

    private func publish() {
        let new = ConnectionState.combining(devices.values.map(\.result))
        guard new != state else { return }
        state = new
        onState(new)
    }
}
