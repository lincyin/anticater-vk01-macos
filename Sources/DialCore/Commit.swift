import Foundation

/// The VK-01 has no transaction command. Check for stale drafts, snapshot, write deltas,
/// and verify the entire configuration. Rollback can only target this same open handle.
package enum Commit {
    @discardableResult
    package static func perform(
        _ link: ReportLink, expecting id: UInt64, from base: Snapshot,
        to target: Snapshot, backup: (Snapshot) throws -> Void
    ) throws -> Snapshot {
        guard link.identity == id, try link.read() == base else { throw DialError.changed }
        let edits = target.changes(from: base)
        guard !edits.isEmpty else { return base }
        for key in edits {
            if let slot = Gesture(rawValue: key) {
                // A changed slot must also be restorable through the normal backup path.
                // Leave opaque slots alone when a different gesture is being edited.
                for state in [base, target] {
                    guard let body = state.action(slot).body else { throw DialError.badDraft }
                    var canonical = state
                    canonical.setBody(body, for: slot)
                    guard canonical[slot] == state[slot] else { throw DialError.badDraft }
                }
            } else {
                var check = base
                check.lamp = target.lamp
                guard check.rows[0] == target.rows[0] else { throw DialError.badDraft }
            }
            _ = try base.frames(for: key)
            _ = try target.frames(for: key)
        }
        do { try backup(base) } catch { throw DialError.noBackup }
        var started: [UInt8] = []
        do {
            for key in edits {
                started.append(key)
                for packet in try target.frames(for: key) { try link.send(packet) }
            }
            let after = try link.read()
            guard after == target else { throw DialError.mismatch }
            return after
        } catch {
            guard link.identity == id else { throw DialError.interrupted }
            do {
                for key in started.reversed() {
                    for packet in try base.frames(for: key) { try link.send(packet) }
                }
                guard try link.read() == base else { throw DialError.mismatch }
            } catch { throw DialError.interrupted }
            throw DialError.reverted
        }
    }
}
