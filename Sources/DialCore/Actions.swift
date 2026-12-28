import Foundation

package enum MediaKey: UInt8, CaseIterable, Sendable {
    case volumeDown = 0xea
    case volumeUp = 0xe9
    case mute = 0xe2
    case dim = 0x70
    case brighten = 0x6f
    case previous = 0xb6
    case playPause = 0xcd
    case next = 0xb5
    case stop = 0xb7
    case rewind = 0xb4
    case forward = 0xb3

    package var title: String {
        switch self {
        case .volumeDown: tr("Volume Down")
        case .volumeUp: tr("Volume Up")
        case .mute: tr("Toggle Mute")
        case .dim: tr("Decrease Display Brightness")
        case .brighten: tr("Increase Display Brightness")
        case .previous: tr("Previous Track")
        case .playPause: tr("Play / Pause")
        case .next: tr("Next Track")
        case .stop: tr("Stop")
        case .rewind: tr("Rewind")
        case .forward: tr("Fast Forward")
        }
    }
}

package enum Modifier: UInt8, CaseIterable, Sendable {
    case control = 0xf1
    case shift, option, command, rightControl, rightShift, rightOption, rightCommand
    package static let primary: [Self] = [.control, .option, .shift, .command]
    package var glyph: String {
        switch self {
        case .control: "⌃"
        case .shift: "⇧"
        case .option: "⌥"
        case .command: "⌘"
        case .rightControl: tr("Right ⌃")
        case .rightShift: tr("Right ⇧")
        case .rightOption: tr("Right ⌥")
        case .rightCommand: tr("Right ⌘")
        }
    }
    package var title: String {
        switch self {
        case .control, .rightControl: "Control"
        case .shift, .rightShift: "Shift"
        case .option, .rightOption: "Option"
        case .command, .rightCommand: "Command"
        }
    }
}

/// USB keyboard usages, independent of the current macOS input source.
package enum KeyNames {
    package static var sections: [(String, [UInt8])] {
        [
            (tr("Common Keys"), [44, 40, 41, 42, 43, 76, 80, 79, 82, 81, 75, 78, 74, 77]),
            (tr("Letters A–M"), Array(4...16)), (tr("Letters N–Z"), Array(17...29)),
            (tr("Numbers"), Array(30...39)), (tr("Punctuation"), [45, 46, 47, 48, 49, 51, 52, 53, 54, 55, 56]),
            ("F1 – F12", Array(58...69)), ("F13 – F24", Array(104...115)),
            (tr("Numeric Keypad"), Array(84...99)),
        ]
    }
    package static var names: [UInt8: String] { allNames[InterfaceLanguage.current] ?? [:] }
    private static let allNames: [InterfaceLanguage: [UInt8: String]] = Dictionary(
        uniqueKeysWithValues: InterfaceLanguage.allCases.map { language in
            var result: [UInt8: String] = [
                40: "Return", 41: "Esc", 42: language.string("Delete ⌫"), 43: "Tab", 44: language.string("Space"),
                45: "−", 46: "=", 47: "[", 48: "]", 49: "\\",
                51: ";", 52: "'", 53: "\u{60}", 54: ",", 55: ".", 56: "/", 57: "Caps Lock", 73: "Insert",
                74: "Home",
                75: "Page Up", 76: language.string("Forward Delete ⌦"), 77: "End", 78: "Page Down", 79: "→",
                80: "←", 81: "↓", 82: "↑",
                84: language.string("Keypad /"), 85: language.string("Keypad ×"), 86: language.string("Keypad −"),
                87: language.string("Keypad +"), 88: language.string("Keypad Enter"),
                98: language.string("Keypad 0"), 99: language.string("Keypad ."),
            ]
            for (index, char) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890".enumerated() {
                result[UInt8(index + 4)] = String(char)
            }
            for i in 0..<12 {
                result[UInt8(58 + i)] = "F\(i+1)"
                result[UInt8(104 + i)] = "F\(i+13)"
            }
            for i in 1...9 { result[UInt8(88 + i)] = String(format: language.string("Keypad %ld"), i) }
            return (language, result)
        })
}

package struct Stroke: Equatable, Sendable {
    package var code: UInt8
    package var modifiers: [Modifier]
    package var delay: Int
    package init(_ code: UInt8, _ modifiers: [Modifier] = [], delay: Int = 0) {
        self.code = code
        self.modifiers = modifiers
        self.delay = delay
    }
    package var title: String {
        modifiers.map(\.glyph).joined() + (KeyNames.names[code] ?? String(format: "0x%02X", code))
    }
    package var size: Int { modifiers.count + 1 }
    var valid: Bool {
        KeyNames.names[code] != nil && (0...60000).contains(delay)
            && modifiers.count <= 4 && Set(modifiers).count == modifiers.count
    }
}

package enum Assignment: Equatable, Sendable {
    case media(MediaKey)
    case keyboard([Stroke])
    case click
    case unknown

    package var title: String {
        switch self {
        case .media(let key): return key.title
        case .keyboard(let keys):
            if let first = keys.first, keys.count == 1, first.delay == 0 { return first.title }
            return tr("%ld-Step Sequence", keys.count)
        case .click: return tr("Left Click")
        case .unknown: return tr("Existing Action")
        }
    }

    package var detail: String {
        if case .keyboard(let list) = self {
            return list.map { ($0.delay > 0 ? "\($0.delay) ms · " : "") + $0.title }.joined(separator: " → ")
        }
        return title
    }

    package var body: Packet? {
        switch self {
        case .unknown: return nil
        case .click: return [3, 1, 4, 0, 0, 0, 0, 0, 1]
        case .media(let key): return [2, 0, 1, 0, 0, key.rawValue]
        case .keyboard(let strokes):
            let count = strokes.reduce(0) { $0 + $1.size }
            guard (1...19).contains(count), strokes.count <= 18, strokes.allSatisfy(\.valid) else { return nil }
            let chord = strokes.count == 1 && count > 1 && strokes[0].delay == 0
            var bytes: Packet = [chord ? 4 : 1, 0, UInt8(count)]
            for stroke in strokes {
                for modifier in stroke.modifiers { bytes += [0, 0, modifier.rawValue] }
                bytes += [UInt8(stroke.delay >> 8), UInt8(stroke.delay & 255), stroke.code]
            }
            return bytes
        }
    }

    static func decode(_ packet: Packet) -> Self {
        guard packet.count == 64, packet[3] == 1 else { return .unknown }
        let count = Int(packet[6])
        if packet[4] == 3 && Array(packet[4...12]) == Self.click.body { return .click }
        guard packet[5] == 0 else { return .unknown }
        if packet[4] == 2, count == 1, packet[7] == 0, packet[8] == 0, let media = MediaKey(rawValue: packet[9]) {
            return .media(media)
        }
        guard packet[4] == 1 || packet[4] == 4, (1...19).contains(count) else { return .unknown }
        var modifiers: [Modifier] = []
        var strokes: [Stroke] = []
        for i in 0..<count {
            let cursor = 7 + 3 * i
            let delay = Int(packet[cursor]) * 256 + Int(packet[cursor + 1])
            let code = packet[cursor + 2]
            if let modifier = Modifier(rawValue: code) {
                guard delay == 0 else { return .unknown }
                modifiers.append(modifier)
            } else {
                let stroke = Stroke(code, modifiers, delay: delay)
                guard stroke.valid else { return .unknown }
                strokes.append(stroke)
                modifiers.removeAll()
            }
        }
        guard modifiers.isEmpty, !strokes.isEmpty, strokes.count <= 18 else { return .unknown }
        return .keyboard(strokes)
    }
}

extension Snapshot {
    package func action(_ gesture: Gesture) -> Assignment { Assignment.decode(self[gesture]) }

    package mutating func assign(_ action: Assignment, to gesture: Gesture) throws {
        guard let body = action.body else { throw DialError.badDraft }
        if self.action(gesture) != action { setBody(body, for: gesture) }
    }

    /// Preserve opaque and reserved bytes of every unchanged slot. Never propagate
    /// unsupported lamp modes or unrecognised actions from a saved profile.
    package func applying(_ saved: Self, slots: [UInt8]) throws -> Self {
        var new = self
        for gesture in Gesture.allCases where slots.contains(gesture.rawValue) && saved[gesture] != self[gesture]
        {
            guard saved.action(gesture) != .unknown else { throw DialError.badDraft }
            try new.assign(saved.action(gesture), to: gesture)
        }
        if slots.contains(0), let light = saved.lamp, lamp != nil { new.lamp = light }
        return new
    }
}
