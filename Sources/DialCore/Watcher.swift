import Foundation
import IOKit.hid

/// Event-based discovery: no polling or device access while idle.
@MainActor
package final class PresenceWatcher {
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    private let changed: @MainActor () -> Void
    private var running = false

    package init(changed: @escaping @MainActor () -> Void) { self.changed = changed }

    package func start() {
        guard !running else { return }
        running = true
        IOHIDManagerSetDeviceMatching(manager, KnobUSB.filter as CFDictionary)
        let notify: IOHIDDeviceCallback = { context, _, _, _ in
            guard let context else { return }
            let owner = Unmanaged<PresenceWatcher>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor [weak owner] in owner?.changed() }
        }
        let token = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, notify, token)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, notify, token)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    package func stop() {
        guard running else { return }
        running = false
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
        IOHIDManagerClose(manager, 0)
    }
}
