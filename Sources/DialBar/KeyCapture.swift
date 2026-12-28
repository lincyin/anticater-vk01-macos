import AppKit
import DialCore
import SwiftUI

/// Listens only to events addressed to this app, while the user explicitly records one chord.
@MainActor
final class KeyCapture: ObservableObject {
    private var token: Any?
    @Published var error: String?

    func stop() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
        error = nil
    }

    func begin(_ reply: @escaping (Stroke?) -> Void) {
        stop()
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, NSApp.keyWindow != nil else { return event }
            if event.isARepeat { return nil }
            if event.keyCode == 53 {
                self.stop()
                reply(nil)
                return nil
            }
            guard let code = Self.usages[event.keyCode] else {
                self.error = tr("Choose this key from the menu to enter it manually.")
                return nil
            }
            var mods: [DialCore.Modifier] = []
            if event.modifierFlags.contains(.control) { mods.append(.control) }
            if event.modifierFlags.contains(.option) { mods.append(.option) }
            if event.modifierFlags.contains(.shift) { mods.append(.shift) }
            if event.modifierFlags.contains(.command) { mods.append(.command) }
            self.stop()
            reply(Stroke(code, mods))
            return nil
        }
    }

    // macOS virtual key codes -> USB keyboard usages (physical ANSI positions).
    static let usages: [UInt16: UInt8] = [
        0: 4, 1: 22, 2: 7, 3: 9, 4: 11, 5: 10, 6: 29, 7: 27, 8: 6, 9: 25, 11: 5, 12: 20, 13: 26,
        14: 8, 15: 21, 16: 28, 17: 23, 18: 30, 19: 31, 20: 32, 21: 33, 22: 35, 23: 34, 24: 46, 25: 38,
        26: 36, 27: 45, 28: 37, 29: 39, 30: 48, 31: 18, 32: 24, 33: 47, 34: 12, 35: 19, 36: 40, 37: 15,
        38: 13, 39: 52, 40: 14, 41: 51, 42: 49, 43: 54, 44: 56, 45: 17, 46: 16, 47: 55, 48: 43, 49: 44,
        50: 53, 51: 42, 53: 41, 65: 99, 67: 85, 69: 87, 75: 84, 76: 88, 78: 86, 82: 98, 83: 89, 84: 90,
        85: 91, 86: 92, 87: 93, 88: 94, 89: 95, 91: 96, 92: 97, 96: 62, 97: 63, 98: 64, 99: 60, 100: 65,
        101: 66, 103: 68, 105: 104, 107: 105, 109: 67, 111: 69, 113: 106, 114: 73, 115: 74, 116: 75,
        117: 76, 118: 61, 119: 77, 120: 59, 121: 78, 122: 58, 123: 80, 124: 79, 125: 81, 126: 82,
        106: 107, 64: 108, 79: 109, 80: 110, 90: 111,
    ]
}
