import XCTest

@testable import DialCore

func report(_ prefix: [UInt8]) -> Packet { prefix + [UInt8](repeating: 0, count: 64 - prefix.count) }

func factory() throws -> Snapshot {
    try Snapshot(packets: [
        report([3, 253, 2, 1, 2, 0, 1, 0, 0, 0xea]),
        report([3, 253, 3, 1, 2, 0, 1, 0, 0, 0xe2]),
        report([3, 253, 4, 1, 2, 0, 1, 0, 0, 0xe9]),
        report([3, 253, 5, 1, 2, 0, 1, 0, 0, 0x70]),
        report([3, 253, 6, 1, 2, 0, 1, 0, 0, 0x6f]),
        report([3, 253, 0, 6, 0, 255, 0, 100, 0]),
    ])
}

final class ReportsTests: XCTestCase {
    func testEverydayBaseline() throws {
        let s = try factory()
        XCTAssertEqual(s.action(.press), .media(.mute))
        XCTAssertEqual(s.action(.left), .media(.volumeDown))
        XCTAssertEqual(s.action(.right), .media(.volumeUp))
        XCTAssertEqual(s.action(.heldLeft), .media(.dim))
        XCTAssertEqual(s.action(.heldRight), .media(.brighten))
        XCTAssertTrue(Preset.everyday.matches(s))
        XCTAssertEqual(s.lamp?.on, false)
        XCTAssertEqual(s.lamp?.brightness, 100)
        XCTAssertEqual(s.lamp?.hex, "#00FF00")
        XCTAssertEqual(Snapshot.query, [3] + [UInt8](repeating: 255, count: 63))
    }

    func testPartialAndMalformedReportsFailClosed() throws {
        let s = try factory()
        for key in Gesture.allCases {
            let list = s.rows.filter { $0.key != key.rawValue }.map(\.value)
            for length in [0, 1, 2, 3, 8, 62, 63, 65, 150] {
                XCTAssertThrowsError(try Snapshot(packets: list + [Array(repeating: 0, count: length)]))
            }
            for (index, bad) in [(0, 4), (1, 252), (2, 9), (3, 2), (6, 20)] {
                var changed = s[key]
                changed[index] = UInt8(bad)
                XCTAssertThrowsError(try Snapshot(packets: list + [changed]))
            }
        }
        XCTAssertThrowsError(
            try Snapshot(packets: Array(s.rows.values) + [report([3, 253, 3, 1, 2, 0, 1, 0, 0, 0xcd])]))
    }

    func testOrderDuplicatesAndMissingLighting() throws {
        let s = try factory()
        XCTAssertEqual(try Snapshot(packets: Array(s.rows.values.reversed()) + [s[.press]]), s)
        var noLamp = try Snapshot(packets: Gesture.allCases.map { s[$0] })
        XCTAssertNil(noLamp.lamp)
        noLamp.lamp = s.lamp
        XCTAssertNil(noLamp.lamp)
        XCTAssertTrue(Preset.everyday.matches(noLamp))
    }

    func testExactWriteBytes() throws {
        var s = try factory()
        try s.assign(.media(.playPause), to: .press)
        XCTAssertEqual(
            try s.frames(for: 3),
            [
                report([3, 253, 3, 1, 2, 0, 1, 0, 0, 0xcd]), report([3, 253, 0x11, 1, 2, 0, 1, 0, 0, 0xcd]),
            ])
        s.lamp?.brightness = 55
        XCTAssertEqual(try s.frames(for: 0), [report([3, 253, 0, 6, 0, 255, 0, 55, 0])])
        s.lamp = Lamp(red: 255, green: 45, blue: 2, brightness: 50, on: true)
        XCTAssertEqual(try s.frames(for: 0), [report([3, 253, 0, 6, 255, 45, 2, 50, 1])])
        XCTAssertThrowsError(try s.frames(for: 0x14))
        for (slot, second) in zip(Gesture.allCases, [16, 17, 18, 19, 21] as [UInt8]) {
            let frames = try s.frames(for: slot.rawValue)
            XCTAssertEqual(frames.count, 2)
            XCTAssertEqual(frames[1][2], second)
            XCTAssertEqual(frames[0].dropFirst(3), frames[1].dropFirst(3))
        }
    }

    func testKeyboardChordSequenceAndClick() throws {
        var s = try factory()
        try s.assign(.keyboard([Stroke(0x1d, [.command])]), to: .heldLeft)
        XCTAssertEqual(s[.heldLeft], report([3, 253, 5, 1, 4, 0, 2, 0, 0, 0xf4, 0, 0, 29]))
        try s.assign(.keyboard([Stroke(0x2c)]), to: .press)
        XCTAssertEqual(s[.press], report([3, 253, 3, 1, 1, 0, 1, 0, 0, 44]))
        let chord = Assignment.keyboard([Stroke(0x1d, [.command], delay: 50)])
        try s.assign(chord, to: .left)
        XCTAssertEqual(s[.left], report([3, 253, 2, 1, 1, 0, 2, 0, 0, 244, 0, 50, 29]))
        let macro = Assignment.keyboard([Stroke(44), Stroke(40, [.control, .option], delay: 60000)])
        try s.assign(macro, to: .right)
        XCTAssertEqual(s[.right], report([3, 253, 4, 1, 1, 0, 4, 0, 0, 44, 0, 0, 241, 0, 0, 243, 234, 96, 40]))
        XCTAssertEqual(s.action(.right), macro)
        try s.assign(.click, to: .heldRight)
        XCTAssertEqual(s[.heldRight], report([3, 253, 6, 1, 3, 1, 4, 0, 0, 0, 0, 0, 1]))
        XCTAssertEqual(s.action(.heldRight), .click)
    }

    func testLengthsAndTiming() throws {
        var s = try factory()
        let invalid: [Assignment] = [
            .keyboard([]), .keyboard([Stroke(1)]), .keyboard([Stroke(4, delay: -1)]),
            .keyboard([Stroke(4, delay: 60001)]), .keyboard([Stroke(4, [.option, .option])]),
            .keyboard(Array(repeating: Stroke(26), count: 19)),
            .keyboard(Array(repeating: Stroke(4, [.control]), count: 10)), .unknown,
        ]
        for input in invalid { XCTAssertThrowsError(try s.assign(input, to: .left)) }
        XCTAssertEqual(s, try factory())
        let max = Assignment.keyboard([Stroke(4, [.control])] + Array(repeating: Stroke(40, delay: 50), count: 17))
        try s.assign(max, to: .left)
        XCTAssertEqual(s.action(.left), max)
        XCTAssertEqual(s[.left].last, 40)
        XCTAssertEqual(s[.left].count, 64)
    }

    func testEnumeratedKeys() throws {
        var s = try factory()
        for code in KeyNames.sections.flatMap(\.1) {
            XCTAssertNotNil(KeyNames.names[code])
            for mask in 0..<16 {
                let mods = Modifier.primary.enumerated().compactMap {
                    mask & (1 << $0.offset) == 0 ? nil : $0.element
                }
                let action = Assignment.keyboard([Stroke(code, mods)])
                try s.assign(action, to: .press)
                XCTAssertEqual(s.action(.press), action)
            }
        }
        for media in MediaKey.allCases {
            try s.assign(.media(media), to: .press)
            XCTAssertEqual(s.action(.press), .media(media))
        }
    }

    func testPresetsLeaveLightAlone() throws {
        let s = try factory()
        for preset in Preset.allCases {
            let state = preset.staged(on: s)
            XCTAssertTrue(preset.matches(state))
            XCTAssertEqual(state.lamp, s.lamp)
            XCTAssertEqual(state, try s.applying(state, slots: Snapshot.order))
            XCTAssertEqual(state, try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(state)))
        }
        XCTAssertEqual(Preset.audio.staged(on: s).changes(from: s), [3, 5, 6])
    }

    func testUnknownFieldsPreserved() throws {
        let s = try factory()
        let odd = report([3, 253, 3, 1, 200, 10, 4, 2, 56, 240])
        let custom = try Snapshot(packets: s.rows.filter { $0.key != 3 }.map(\.value) + [odd])
        XCTAssertEqual(custom.action(.press), .unknown)
        var edit = custom
        try edit.assign(.media(.forward), to: .heldLeft)
        XCTAssertEqual(edit[.press], odd)
        XCTAssertEqual(edit.changes(from: custom), [5])
        XCTAssertThrowsError(try s.applying(custom, slots: [3]))
    }
}
