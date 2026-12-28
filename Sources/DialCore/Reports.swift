import Foundation

/// All offsets in this module include the USB report ID.
package enum Gesture: UInt8, CaseIterable, Codable, Sendable {
    case left = 2
    case press = 3
    case right = 4
    case heldLeft = 5
    case heldRight = 6

    package static let displayOrder: [Self] = [.left, .right, .press, .heldLeft, .heldRight]

    var companion: UInt8 {
        switch self {
        case .left: 0x10
        case .press: 0x11
        case .right: 0x12
        case .heldLeft: 0x13
        case .heldRight: 0x15
        }
    }

    package var label: String {
        switch self {
        case .left: tr("Turn Left")
        case .right: tr("Turn Right")
        case .press: tr("Press")
        case .heldLeft: tr("Hold & Turn Left")
        case .heldRight: tr("Hold & Turn Right")
        }
    }
}

package enum DialError: LocalizedError, Equatable {
    case offline, ambiguous, invalidDevice
    case denied(Int32)
    case transport(Int32)
    case incomplete, malformed
    case changed, badDraft, noBackup, mismatch, reverted, interrupted

    package var errorDescription: String? {
        switch self {
        case .offline: tr("Connect the VK-01 with a USB data cable.")
        case .ambiguous: tr("More than one knob is connected. Connect only the one you want to configure.")
        case .invalidDevice: tr("This USB interface does not match a supported knob.")
        case .denied(let code):
            tr("Could not open the knob (%@). Quit other configuration tools and try again.", Self.hex(code))
        case .transport(let code): tr("USB communication failed (%@). Reconnect the knob.", Self.hex(code))
        case .incomplete: tr("Some gestures are missing. Check the cable and read the settings again.")
        case .malformed: tr("The knob returned invalid data. The operation stopped.")
        case .changed: tr("The device or its settings changed. Read the settings again and review your draft.")
        case .badDraft: tr("Some settings cannot be written safely. Choose the actions again.")
        case .noBackup: tr("Backup failed. The write was canceled. Check the available disk space.")
        case .mismatch: tr("The settings on the knob do not match the requested changes.")
        case .reverted: tr("Verification failed. The original settings were restored and verified.")
        case .interrupted:
            tr("Write interrupted. Reconnect and check the settings. Restore the pre-write backup if needed.")
        }
    }

    private static func hex(_ code: Int32) -> String { String(format: "%08X", code) }
}

package struct Lamp: Codable, Equatable, Sendable {
    package var red: UInt8
    package var green: UInt8
    package var blue: UInt8
    package var brightness: UInt8
    package var on: Bool
    package init(red: UInt8, green: UInt8, blue: UInt8, brightness: UInt8, on: Bool) {
        self.red = red
        self.green = green
        self.blue = blue
        self.brightness = brightness
        self.on = on
    }
    package var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
}

package typealias Packet = [UInt8]

package struct Snapshot: Codable, Equatable, Sendable {
    package private(set) var rows: [UInt8: Packet]
    package static let query: Packet = [3] + Array(repeating: 255, count: 63)
    package static let order = Gesture.allCases.map(\.rawValue) + [0]

    package init(packets: [Packet]) throws {
        var result: [UInt8: Packet] = [:]
        for p in packets {
            guard p.count == 64, p[0] == 3, p[1] == 0xfd, Self.order.contains(p[2]) else { continue }
            if let previous = result[p[2]], previous != p { throw DialError.malformed }
            if p[2] != 0 {
                guard p[3] == 1, p[6] <= 19 else { throw DialError.malformed }
            }
            result[p[2]] = p
        }
        guard Gesture.allCases.allSatisfy({ result[$0.rawValue] != nil }) else { throw DialError.incomplete }
        rows = result
    }

    private enum CodingKeys: String, CodingKey { case packets }
    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let input = try container.decode([Data].self, forKey: .packets)
        try self.init(packets: input.map { Array($0) })
        guard input.count == rows.count else { throw DialError.malformed }
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.order.compactMap { rows[$0].map { Data($0) } }, forKey: .packets)
    }

    package subscript(_ gesture: Gesture) -> Packet { rows[gesture.rawValue]! }

    package var lamp: Lamp? {
        get {
            guard let p = rows[0], p[3] == 6, p[7] <= 100, p[8] < 2 else { return nil }
            return Lamp(red: p[4], green: p[5], blue: p[6], brightness: p[7], on: p[8] == 1)
        }
        set {
            guard lamp != nil, let newValue, newValue.brightness <= 100 else { return }
            rows[0]?.replaceSubrange(
                4...8,
                with: [
                    newValue.red, newValue.green, newValue.blue,
                    newValue.brightness, newValue.on ? 1 : 0,
                ])
        }
    }

    package mutating func setBody(_ body: [UInt8], for gesture: Gesture) {
        guard body.count <= 60, body.count >= 6 else { return }
        rows[gesture.rawValue] =
            [3, 0xfd, gesture.rawValue, 1] + body + Array(repeating: 0, count: 60 - body.count)
    }

    package func changes(from original: Self) -> [UInt8] {
        Self.order.filter { original.rows[$0] != rows[$0] }
    }

    package func frames(for index: UInt8) throws -> [Packet] {
        guard let raw = rows[index], raw.count == 64, raw[0] == 3, raw[1] == 0xfd, raw[2] == index else {
            throw DialError.badDraft
        }
        if index == 0 {
            guard lamp != nil else { throw DialError.badDraft }
            return [raw]
        }
        guard let action = Gesture(rawValue: index), raw[3] == 1 else { throw DialError.badDraft }
        var companion = raw
        companion[2] = action.companion
        return [raw, companion]
    }
}
