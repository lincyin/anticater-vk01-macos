import Foundation

package enum Preset: String, CaseIterable, Sendable {
    case everyday, audio, reading, browser, video, drawing, slides

    package var name: String {
        switch self {
        case .everyday: tr("Everyday")
        case .audio: tr("Music")
        case .reading: tr("Reading")
        case .browser: tr("Browsing")
        case .video: tr("Video Editing")
        case .drawing: tr("Drawing")
        case .slides: tr("Slides")
        }
    }

    package var summary: String {
        switch self {
        case .everyday: tr("Volume, mute, and display brightness")
        case .audio: tr("Volume, playback, and track selection")
        case .reading: tr("Page navigation, actual size, and zoom")
        case .browser: tr("Switch tabs, reload, and navigate history")
        case .video: tr("Step through frames, play, and seek")
        case .drawing: tr("Brush size, undo, and zoom")
        case .slides: tr("Change slides, toggle blackout, and jump to either end")
        }
    }

    /// Left, right, press, pressed left, pressed right. App-specific presets use
    /// standard shortcuts. They do not launch or monitor any application.
    private var assignments: [Assignment] {
        func key(_ usage: UInt8, _ mods: [Modifier] = []) -> Assignment { .keyboard([Stroke(usage, mods)]) }
        switch self {
        case .everyday:
            return [.media(.volumeDown), .media(.volumeUp), .media(.mute), .media(.dim), .media(.brighten)]
        case .audio:
            return [.media(.volumeDown), .media(.volumeUp), .media(.playPause), .media(.previous), .media(.next)]
        case .reading:
            return [key(75), key(78), key(39, [.command]), key(45, [.command]), key(46, [.command])]
        case .browser:
            return [
                key(43, [.control, .shift]), key(43, [.control]), key(21, [.command]), key(47, [.command]),
                key(48, [.command]),
            ]
        case .video:
            return [key(80), key(79), key(44), key(80, [.shift]), key(79, [.shift])]
        case .drawing:
            return [key(47), key(48), key(29, [.command]), key(45, [.command]), key(46, [.command])]
        case .slides:
            return [key(80), key(79), key(5), key(74), key(77)]
        }
    }

    package func staged(on base: Snapshot) -> Snapshot {
        var result = base
        for (gesture, action) in zip(Gesture.displayOrder, assignments) {
            try? result.assign(action, to: gesture)
        }
        return result
    }

    package func matches(_ snapshot: Snapshot) -> Bool {
        Gesture.displayOrder.map { snapshot.action($0) } == assignments
    }
}

package struct SavedProfile: Codable, Identifiable, Equatable, Sendable {
    package var id = UUID()
    package var name: String
    package let state: Snapshot
    package var created = Date()
    package init(name: String, state: Snapshot) {
        self.name = name
        self.state = state
    }
}

/// All backups are local. Do not write HID frames, keys, or serial numbers to logs.
package struct Vault: Sendable {
    package enum Backup: String { case initial, beforeWrite, earlierWrite }
    package let folder: URL

    package init(folder: URL? = nil) {
        self.folder =
            folder
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DialBar", isDirectory: true)
    }

    private func url(_ stem: String) -> URL { folder.appendingPathComponent(stem).appendingPathExtension("json") }

    private func save<T: Codable & Equatable>(_ value: T, as stem: String) throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let target = url(stem)
        try JSONEncoder().encode(value).write(to: target, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        guard try JSONDecoder().decode(T.self, from: Data(contentsOf: target)) == value else {
            throw DialError.noBackup
        }
    }

    package func backup(_ type: Backup) -> Snapshot? {
        try? JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: url(type.rawValue)))
    }

    package func captureInitial(_ snapshot: Snapshot) throws {
        guard try existingBackup(.initial) == nil else { return }
        try save(snapshot, as: Backup.initial.rawValue)
    }

    /// An unreadable file must not be mistaken for an empty backup slot.
    private func existingBackup(_ type: Backup) throws -> Snapshot? {
        guard FileManager.default.fileExists(atPath: url(type.rawValue).path) else { return nil }
        guard let snapshot = backup(type) else { throw DialError.noBackup }
        return snapshot
    }

    package func captureBeforeWrite(_ snapshot: Snapshot, restoring target: Snapshot? = nil) throws {
        try captureInitial(snapshot)
        let previous = try existingBackup(.beforeWrite)
        let earlier = try existingBackup(.earlierWrite)
        guard previous != snapshot else { return }
        // Preserve the restore source even if the cable is unplugged during a retry.
        // Compare staged settings because a compatible device can have different reserved bytes.
        let usingEarlier: Bool
        if let target, let earlier {
            usingEarlier = (try? snapshot.applying(earlier, slots: Snapshot.order)) == target
        } else {
            usingEarlier = false
        }
        if let previous, !usingEarlier {
            try save(previous, as: Backup.earlierWrite.rawValue)
        }
        try save(snapshot, as: Backup.beforeWrite.rawValue)
    }

    package func profiles() throws -> [SavedProfile] {
        let target = url("profiles")
        if !FileManager.default.fileExists(atPath: target.path) { return [] }
        let all = try JSONDecoder().decode([SavedProfile].self, from: Data(contentsOf: target))
        guard Set(all.map(\.id)).count == all.count else { throw DialError.malformed }
        return all
    }

    package func replaceProfiles(_ profiles: [SavedProfile]) throws { try save(profiles, as: "profiles") }
}
