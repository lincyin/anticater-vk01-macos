import XCTest

@testable import DialCore

private final class SimulatedDevice: ReportLink {
    var identity: UInt64 = 90
    var faultAt: Int?
    var disconnectAt: Int?
    var ignoreAt: Int?
    var commands: [Packet] = []
    var snapshots = 0
    var state: Snapshot

    init(_ state: Snapshot) { self.state = state }
    func read() throws -> Snapshot {
        snapshots += 1
        if identity == 0 { throw DialError.offline }
        return state
    }
    func send(_ frame: Packet) throws {
        commands.append(frame)
        let position = commands.count
        if position == disconnectAt { identity = 0 }
        guard identity != 0 else { throw DialError.offline }
        if position == faultAt { throw DialError.transport(-2) }
        guard ignoreAt != position, Snapshot.order.contains(frame[2]) else { return }
        let unchanged = state.rows.filter { $0.key != frame[2] }.map(\.value)
        state = try Snapshot(packets: unchanged + [frame])
    }
}

final class CommitTests: XCTestCase {
    func testBackupThenChangedSlotsOnly() throws {
        let initial = try factory()
        var target = Preset.audio.staged(on: initial)
        target.lamp?.brightness = 70
        let link = SimulatedDevice(initial)
        var saved: Snapshot?
        let after = try Commit.perform(link, expecting: 90, from: initial, to: target) { state in
            XCTAssertEqual(link.commands.count, 0)
            saved = state
        }
        XCTAssertEqual(saved, initial)
        XCTAssertEqual(after, target)
        XCTAssertEqual(link.commands.map { $0[2] }, [3, 17, 5, 19, 6, 21, 0])
        XCTAssertEqual(link.snapshots, 2)
        XCTAssertEqual(link.state, target)
    }

    func testNoOpAndStaleDevice() throws {
        let s = try factory()
        let link = SimulatedDevice(s)
        let target = Preset.browser.staged(on: s)
        let fail: (Snapshot) throws -> Void = { _ in XCTFail("Must not create a backup for this operation") }
        XCTAssertEqual(try Commit.perform(link, expecting: 90, from: s, to: s, backup: fail), s)
        XCTAssertThrowsError(try Commit.perform(link, expecting: 99, from: s, to: target, backup: fail)) {
            XCTAssertEqual($0 as? DialError, .changed)
        }
        link.state = Preset.audio.staged(on: s)
        XCTAssertThrowsError(try Commit.perform(link, expecting: 90, from: s, to: target, backup: fail)) {
            XCTAssertEqual($0 as? DialError, .changed)
        }
        XCTAssertTrue(link.commands.isEmpty)
    }

    func testDiskFailureCancelsWrite() throws {
        let s = try factory()
        let link = SimulatedDevice(s)
        XCTAssertThrowsError(
            try Commit.perform(link, expecting: 90, from: s, to: Preset.audio.staged(on: s)) { _ in
                throw CocoaError(.fileWriteOutOfSpace)
            }
        ) { XCTAssertEqual($0 as? DialError, .noBackup) }
        XCTAssertTrue(link.commands.isEmpty)
        XCTAssertEqual(link.state, s)
    }

    func testAllWriteFailurePositionsRollback() throws {
        let initial = try factory()
        var target = Preset.video.staged(on: initial)
        target.lamp?.on = true
        for position in 1...11 {
            let link = SimulatedDevice(initial)
            link.faultAt = position
            XCTAssertThrowsError(try Commit.perform(link, expecting: 90, from: initial, to: target) { _ in }) {
                XCTAssertEqual($0 as? DialError, .reverted)
            }
            XCTAssertEqual(link.state, initial)
            XCTAssertEqual(link.snapshots, 2)
        }
    }

    func testSilentFailureDetected() throws {
        let initial = try factory()
        let link = SimulatedDevice(initial)
        link.ignoreAt = 1
        XCTAssertThrowsError(
            try Commit.perform(link, expecting: 90, from: initial, to: Preset.audio.staged(on: initial)) { _ in }
        ) {
            XCTAssertEqual($0 as? DialError, .reverted)
        }
        XCTAssertEqual(link.state, initial)
        XCTAssertEqual(link.snapshots, 3)
    }

    func testUnplugDoesNotTouchReplacement() throws {
        let s = try factory()
        let link = SimulatedDevice(s)
        link.disconnectAt = 3
        var copy: Snapshot?
        XCTAssertThrowsError(
            try Commit.perform(link, expecting: 90, from: s, to: Preset.audio.staged(on: s)) { copy = $0 }
        ) {
            XCTAssertEqual($0 as? DialError, .interrupted)
        }
        XCTAssertEqual(link.commands.count, 3)
        XCTAssertEqual(copy, s)
    }

    func testUnrecognisedTargetAndHiddenBytesAreRejected() throws {
        let original = try factory()
        for (key, offset) in [(UInt8(3), 4), (3, 62), (0, 20), (0, 8)] {
            let link = SimulatedDevice(original)
            var raw = try XCTUnwrap(original.rows[key])
            raw[offset] = 129
            let target = try Snapshot(packets: original.rows.filter { $0.key != key }.map(\.value) + [raw])
            XCTAssertThrowsError(
                try Commit.perform(link, expecting: 90, from: original, to: target) { _ in
                    XCTFail("unexpected backup")
                }
            ) {
                XCTAssertEqual($0 as? DialError, .badDraft)
            }
            XCTAssertTrue(link.commands.isEmpty)
        }
    }

    func testUnknownAndNoncanonicalOriginalsAreProtectedPerGesture() throws {
        let original = try factory()
        for offset in [4, 62] {
            var raw = original[.press]
            raw[offset] = 129
            let custom = try Snapshot(
                packets: original.rows.filter { $0.key != Gesture.press.rawValue }.map(\.value) + [raw])
            let link = SimulatedDevice(custom)
            let target = Preset.audio.staged(on: custom)
            XCTAssertThrowsError(
                try Commit.perform(link, expecting: 90, from: custom, to: target) { _ in
                    XCTFail("A rejected edit must leave the backup slots intact")
                }
            ) { XCTAssertEqual($0 as? DialError, .badDraft) }
            XCTAssertTrue(link.commands.isEmpty)

            var separate = custom
            try separate.assign(.media(.previous), to: .heldLeft)
            try Commit.perform(link, expecting: 90, from: custom, to: separate) { XCTAssertEqual($0, custom) }
            XCTAssertEqual(link.commands.map { $0[2] }, [5, 0x13])
            XCTAssertEqual(link.state[.press], raw)
            XCTAssertEqual(try link.state.applying(custom, slots: Snapshot.order), custom)
        }
    }

    func testRestoreSourceSurvivesRollbackAndRepeatedDisconnects() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let vault = Vault(folder: folder)
        let initial = try factory()
        let source = Preset.audio.staged(on: initial)
        try vault.captureInitial(initial)
        try vault.captureBeforeWrite(source)
        var current = Preset.drawing.staged(on: initial)

        // Restore a non-initial backup. First roll back cleanly, then interrupt two attempts
        // at different intermediate configurations, reopening the vault between attempts.
        for attempt in 0...3 {
            let link = SimulatedDevice(current)
            if attempt == 0 { link.faultAt = 2 }
            if attempt == 1 || attempt == 2 { link.disconnectAt = 3 }
            let target = try current.applying(source, slots: Snapshot.order)
            let write = {
                try Commit.perform(link, expecting: 90, from: current, to: target) {
                    try vault.captureBeforeWrite($0, restoring: target)
                }
            }
            if attempt == 3 {
                XCTAssertEqual(try write(), source)
            } else {
                XCTAssertThrowsError(try write()) {
                    XCTAssertEqual($0 as? DialError, attempt == 0 ? .reverted : .interrupted)
                }
            }
            let reopened = Vault(folder: folder)
            XCTAssertEqual(reopened.backup(.initial), initial)
            XCTAssertEqual(reopened.backup(.beforeWrite), current)
            XCTAssertEqual(reopened.backup(.earlierWrite), source)
            current = link.state
        }
    }

    func testCorruptBackupStopsWriteBeforeRotation() throws {
        let original = try factory()
        let target = Preset.audio.staged(on: original)
        for damaged in [Vault.Backup.beforeWrite, .earlierWrite] {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            let vault = Vault(folder: folder)
            try vault.captureBeforeWrite(Preset.video.staged(on: original))
            try vault.captureBeforeWrite(Preset.drawing.staged(on: original))
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            try Data("invalid".utf8).write(to: folder.appendingPathComponent(damaged.rawValue + ".json"))
            let before = try files.map { try Data(contentsOf: $0) }
            let link = SimulatedDevice(original)
            XCTAssertThrowsError(
                try Commit.perform(link, expecting: 90, from: original, to: target) {
                    try vault.captureBeforeWrite($0, restoring: target)
                }
            ) { XCTAssertEqual($0 as? DialError, .noBackup) }
            XCTAssertTrue(link.commands.isEmpty)
            XCTAssertEqual(try files.map { try Data(contentsOf: $0) }, before)
        }
    }

    func testEveryProfileCommitsAndRestores() throws {
        let original = try factory()
        let link = SimulatedDevice(original)
        for preset in Preset.allCases {
            let target = preset.staged(on: original)
            try Commit.perform(link, expecting: 90, from: original, to: target) { _ in }
            XCTAssertEqual(link.state, target)
            try Commit.perform(link, expecting: 90, from: target, to: original) { _ in }
            XCTAssertEqual(link.state, original)
        }
    }

    func testVaultRoundtrip() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let vault = Vault(folder: folder)
        let s = try factory()
        try vault.captureInitial(s)
        let updated = Preset.drawing.staged(on: s)
        try vault.captureBeforeWrite(updated)
        XCTAssertEqual(vault.backup(.initial), s)
        XCTAssertEqual(vault.backup(.beforeWrite), updated)
        let named = [
            SavedProfile(name: "画笔", state: updated), SavedProfile(name: "音乐", state: Preset.audio.staged(on: s)),
        ]
        try vault.replaceProfiles(named)
        XCTAssertEqual(try vault.profiles(), named)
        try Data("invalid".utf8).write(to: folder.appendingPathComponent("initial.json"))
        XCTAssertThrowsError(try vault.captureBeforeWrite(s))
        XCTAssertNil(vault.backup(.initial))
        XCTAssertEqual(vault.backup(.beforeWrite), updated)
    }
}
