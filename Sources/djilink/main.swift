// Maps the DJI Mic Mini 2 receiver's Link button (HID Volume Up) to a keystroke.
// Usage: djilink [--keycode 49] [--flags option] [--product 0x4011] [--no-seize] [--list] [--log-events]
import DjilinkCore
import Foundation
import IOKit.hid

let options = CLIOptions(CommandLine.arguments.dropFirst())

func warn(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

if options.list {
    let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: DJI.vendorID] as CFDictionary)
    IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
    let devices = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []
    if devices.isEmpty { print("No DJI (vendor 0x2ca3) HID devices found.") }
    for d in devices {
        let name = IOHIDDeviceGetProperty(d, kIOHIDProductKey as CFString) as? String ?? "?"
        let pid = IOHIDDeviceGetProperty(d, kIOHIDProductIDKey as CFString) as? Int ?? 0
        print(String(format: "%@  product=0x%04x", name, pid))
    }
    exit(0)
}

let listener = HIDListener(productID: options.productID, seize: options.seize)
listener.onOpen = { warn("djilink: open result \($0) (seize=\(options.seize))") }
listener.onState = {
    switch $0 {
    case .connected: break
    case .disconnected: warn("djilink: receiver removed")
    case .inUseByAnotherProcess: warn("djilink: receiver is in use by another process"); exit(1)
    case .notPermitted: warn("djilink: not permitted; allow Input Monitoring in System Settings"); exit(1)
    case .failed: exit(1)
    }
}

if options.logEvents {
    setvbuf(stdout, nil, _IOLBF, 0)
    var timebase = mach_timebase_info_data_t()
    mach_timebase_info(&timebase)
    let start = mach_absolute_time()
    let clock = DateFormatter()
    clock.dateFormat = "HH:mm:ss.SSS"
    listener.onDevice = { device in
        let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "?"
        print("device: \(name)")
        let elements = IOHIDDeviceCopyMatchingElements(device, nil, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement] ?? []
        for e in elements {
            print(String(format: "  element page=0x%04x usage=0x%04x type=%u report=%u logical=%ld..%ld",
                         IOHIDElementGetUsagePage(e), IOHIDElementGetUsage(e), IOHIDElementGetType(e).rawValue,
                         IOHIDElementGetReportID(e), IOHIDElementGetLogicalMin(e), IOHIDElementGetLogicalMax(e)))
        }
    }
    listener.onEvent = { event in
        let ms = (Double(event.timestamp) - Double(start)) * Double(timebase.numer) / Double(timebase.denom) / 1e6
        print(String(format: "%@ +%.1fms page=0x%04x usage=0x%04x value=%ld",
                     clock.string(from: Date()), ms, event.usagePage, event.usage, event.value))
    }
    warn("djilink: logging HID events; no keys are sent. Ctrl-C to stop.")
} else {
    // Posts without a preflight check, so that macOS shows its prompt.
    let sender = KeySender(canPost: { true })
    listener.onEvent = { if $0.isLinkPress { sender.send(options.action) } }
}

listener.start()
CFRunLoopRun()
