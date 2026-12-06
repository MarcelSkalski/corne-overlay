import Foundation
import IOKit.hid

/// Talks to the Corne over Raw HID (see miryoku_overlay.c in the firmware).
/// Sends a heartbeat every second; the keyboard answers with the layer state
/// and pushes every layer change while heartbeats keep coming.
final class HIDLink {
    struct State {
        var layerState: UInt32
        var defaultLayerState: UInt32
        var highestLayer: Int
    }

    var onState: ((State) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?

    private static let vendorID = 0x4653      // foostan (Corne)
    private static let productID = 0x0001
    private static let rawUsagePage = 0xFF60  // QMK Raw HID
    private static let rawUsage = 0x61
    private static let reportSize = 32

    private let manager: IOHIDManager
    private var devices: [IOHIDDevice] = []
    private var heartbeat: Timer?

    init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    func start() {
        let matching: [String: Any] = [
            kIOHIDVendorIDKey: Self.vendorID,
            kIOHIDProductIDKey: Self.productID,
            kIOHIDDeviceUsagePageKey: Self.rawUsagePage,
            kIOHIDDeviceUsageKey: Self.rawUsage,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDLink>.fromOpaque(context).takeUnretainedValue().attach(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<HIDLink>.fromOpaque(context).takeUnretainedValue().detach(device)
        }, context)
        IOHIDManagerRegisterInputReportCallback(manager, { context, _, _, _, _, report, length in
            guard let context else { return }
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            Unmanaged<HIDLink>.fromOpaque(context).takeUnretainedValue().handle(bytes)
        }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

        heartbeat = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.sendHello()
        }
    }

    var isConnected: Bool { !devices.isEmpty }

    private func attach(_ device: IOHIDDevice) {
        guard !devices.contains(where: { $0 === device }) else { return }
        devices.append(device)
        onConnectionChange?(true)
        sendHello()
    }

    private func detach(_ device: IOHIDDevice) {
        devices.removeAll { $0 === device }
        if devices.isEmpty { onConnectionChange?(false) }
    }

    private func sendHello() {
        var buf = [UInt8](repeating: 0, count: Self.reportSize)
        buf[0] = UInt8(ascii: "M")
        buf[1] = UInt8(ascii: "O")
        buf[2] = 1      // protocol version
        buf[3] = 0x01   // hello / heartbeat
        buf[4] = 1      // host OS: macOS (the keyboard then sends ⌘ clipboard shortcuts)
        for device in devices {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, buf, buf.count)
        }
    }

    private func handle(_ bytes: [UInt8]) {
        guard bytes.count >= 13,
              bytes[0] == UInt8(ascii: "M"), bytes[1] == UInt8(ascii: "O"),
              bytes[3] == 0x02 else { return }
        func u32(_ i: Int) -> UInt32 {
            UInt32(bytes[i]) | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2]) << 16 | UInt32(bytes[i + 3]) << 24
        }
        onState?(State(layerState: u32(4), defaultLayerState: u32(8), highestLayer: Int(bytes[12])))
    }
}
