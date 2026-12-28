import Foundation
import IOKit.hid

/// Only the configuration collection. Never opens the keyboard, pointer or consumer collection.
package enum KnobUSB {
    static let filter: [String: Any] = [
        "Transport": "USB", "VendorID": 0x05ac, "ProductID": 0x022c,
        "PrimaryUsagePage": 0xff00, "PrimaryUsage": 1,
    ]
    static let descriptor = Data([
        0x06, 0x00, 0xff, 0x09, 0x01, 0xa1, 0x01, 0x85, 0x03, 0x09, 0x02, 0x15,
        0x00, 0x26, 0xff, 0x00, 0x75, 0x08, 0x95, 0x3f, 0x91, 0x02, 0x09, 0x03,
        0x15, 0x00, 0x26, 0xff, 0x00, 0x75, 0x08, 0x95, 0x3f, 0x81, 0x02, 0xc0,
    ])
    static func valid(_ device: IOHIDDevice) -> Bool {
        func property(_ key: String) -> AnyObject? { IOHIDDeviceGetProperty(device, key as CFString) }
        return property("ReportDescriptor") as? Data == descriptor
            && property("Manufacturer") as? String == "Jieli Technology"
            && property("MaxInputReportSize") as? Int == 64
            && property("MaxOutputReportSize") as? Int == 64
    }

    /// Use from a serial background queue. Each entire transaction runs on one thread/run loop.
    package static func connect<T>(_ perform: (USBConnection) throws -> T) throws -> T {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        IOHIDManagerSetDeviceMatching(manager, filter as CFDictionary)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        guard let device = devices.first else { throw DialError.offline }
        guard devices.count == 1 else { throw DialError.ambiguous }
        guard valid(device) else { throw DialError.invalidDevice }
        let connection = try USBConnection(device)
        defer { connection.close() }
        return try withExtendedLifetime(manager) { try perform(connection) }
    }
}

package protocol ReportLink: AnyObject {
    var identity: UInt64 { get }
    func read() throws -> Snapshot
    func send(_ frame: Packet) throws
}

package final class USBConnection: ReportLink {
    private let device: IOHIDDevice
    private let loop: CFRunLoop = CFRunLoopGetCurrent()
    private let buffer: UnsafeMutablePointer<UInt8>
    private var reports: [Packet] = []
    private var fault: DialError?
    package let identity: UInt64

    fileprivate init(_ device: IOHIDDevice) throws {
        self.device = device
        var id: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &id) == KERN_SUCCESS,
            id != 0
        else { throw DialError.invalidDevice }
        identity = id
        let status = IOHIDDeviceOpen(device, 0)
        guard status == kIOReturnSuccess else { throw DialError.denied(status) }
        buffer = .allocate(capacity: 64)
        IOHIDDeviceRegisterInputReportCallback(
            device, buffer, 64,
            { context, result, _, type, id, bytes, size in
                guard let context else { return }
                let link = Unmanaged<USBConnection>.fromOpaque(context).takeUnretainedValue()
                if result != kIOReturnSuccess {
                    link.fault = .transport(result)
                    return
                }
                guard type == kIOHIDReportTypeInput, id == 3, size == 64, link.reports.count < 32 else { return }
                link.reports.append(Array(UnsafeBufferPointer(start: bytes, count: size)))
            }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, loop, CFRunLoopMode.defaultMode.rawValue)
    }

    fileprivate func close() {
        IOHIDDeviceUnscheduleFromRunLoop(device, loop, CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
        IOHIDDeviceClose(device, 0)
        buffer.deallocate()
    }

    private func transmit(_ report: Packet) throws {
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 3, report, report.count)
        guard result == kIOReturnSuccess else { throw DialError.transport(result) }
    }

    package func send(_ frame: Packet) throws {
        guard frame.count == 64, frame.starts(with: [3, 0xfd]),
            Snapshot.order.contains(frame[2]) || Gesture.allCases.contains(where: { $0.companion == frame[2] })
        else { throw DialError.badDraft }
        try transmit(frame)
        CFRunLoopRunInMode(.defaultMode, 0.085, false)
    }

    package func read() throws -> Snapshot {
        CFRunLoopRunInMode(.defaultMode, 0.015, false)
        reports.removeAll(keepingCapacity: true)
        fault = nil
        try transmit(Snapshot.query)
        let start = ProcessInfo.processInfo.systemUptime
        var readyAt: TimeInterval?
        while ProcessInfo.processInfo.systemUptime - start < 1.8 {
            CFRunLoopRunInMode(.defaultMode, 0.025, true)
            if let fault { throw fault }
            let now = ProcessInfo.processInfo.systemUptime
            let seen = Set(reports.filter { $0[0] == 3 && $0[1] == 0xfd }.map { $0[2] })
            if Gesture.allCases.allSatisfy({ seen.contains($0.rawValue) }) {
                if readyAt == nil { readyAt = now }
                if seen.contains(0) || now - (readyAt ?? now) > 0.28 { break }
            }
        }
        return try Snapshot(packets: reports)
    }
}
