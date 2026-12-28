import AppKit
import DialCore
import SwiftUI

enum Subpage: Equatable {
    case edit(DialCore.Gesture, sequence: Bool)
    case light
    case result
    case confirm
    case saveProfile
    case deleteProfile(SavedProfile)
    case preview
    case about
    case quit
}

@MainActor
final class DialModel: ObservableObject {
    typealias Slot = DialCore.Gesture
    @Published var page: Subpage?
    @Published private(set) var current: Snapshot?
    @Published private(set) var draft: Snapshot?
    @Published private(set) var profiles: [SavedProfile] = []
    @Published private(set) var attachedID: UInt64?
    @Published private(set) var loading = false
    @Published private(set) var writing = false
    @Published private(set) var lastRead: Date?
    @Published var message: String?
    @Published var problem: String?
    @Published var captureKeys = false
    @Published private(set) var initial: Snapshot?
    @Published private(set) var previous: Snapshot?
    @Published private(set) var earlier: Snapshot?

    let vault: Vault
    private let worker = DispatchQueue(label: "app.dialbar.usb", qos: .userInitiated)
    private var reloadRequested = false
    private var refreshTask: Task<Void, Never>?
    private var storageOK = true
    var statusChanged: (() -> Void)?
    var connected: Bool { attachedID != nil }
    var busy: Bool { loading || writing }
    var pending: [UInt8] {
        guard let current, let draft else { return [] }
        return draft.changes(from: current)
    }
    var dirty: Bool { !pending.isEmpty }
    var writable: Bool { connected && !busy && dirty && current != nil }
    var currentPreset: Preset? {
        guard let draft else { return nil }
        return Preset.allCases.first { $0.matches(draft) }
    }

    init(vault: Vault = Vault()) {
        self.vault = vault
        loadLibrary()
    }

    var selectedName: String {
        if let match = profiles.first(where: { $0.state == draft }) { return match.name }
        return currentPreset?.name ?? tr("Custom")
    }

    func back() {
        captureKeys = false
        page = nil
    }

    func loadLibrary() {
        initial = vault.backup(.initial)
        previous = vault.backup(.beforeWrite)
        earlier = vault.backup(.earlierWrite)
        do {
            profiles = try vault.profiles()
            storageOK = true
        } catch {
            storageOK = false
            problem = tr("Profiles could not be read. Saving is paused to protect the original file.")
        }
    }

    func queueRead() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    func refresh() {
        if busy {
            reloadRequested = true
            return
        }
        loading = true
        let vault = vault
        worker.async { [weak self] in
            let result = Result { try KnobUSB.connect { link in (link.identity, try link.read()) } }
            var canSave = true
            if case .success((_, let state)) = result {
                do { try vault.captureInitial(state) } catch { canSave = false }
            }
            let saved = canSave
            DispatchQueue.main.async { [weak self] in
                self?.finishRead(result, canSave: saved)
            }
        }
    }

    func finishRead(_ result: Result<(UInt64, Snapshot), Error>, canSave: Bool) {
        loading = false
        switch result {
        case .success((let id, let state)):
            let edits = pending
            let changed = (current != nil && current != state) || (attachedID != nil && attachedID != id)
            let old = draft
            current = state
            attachedID = id
            lastRead = Date()
            problem = nil
            message = nil
            draft = state
            if let old, !edits.isEmpty {
                do {
                    draft = try state.applying(old, slots: edits)
                    if changed { problem = tr("The device settings changed. Review your edits before writing.") }
                } catch {
                    problem = tr("The available actions changed. Choose a profile again.")
                }
            }
            if changed && (page == .confirm || isEditing) { page = nil }
            loadLibrary()
            if !canSave { problem = DialError.noBackup.localizedDescription }
        case .failure(let error):
            attachedID = nil
            if !dirty {
                current = nil
                draft = nil
            }
            if page == .confirm || (draft == nil && isEditing) { page = nil }
            problem = (error as? DialError == .offline) ? nil : error.localizedDescription
            message = nil
        }
        endOperation()
    }

    var isEditing: Bool {
        if case .edit = page { return true }
        if page == .light { return true }
        return false
    }

    private func endOperation() {
        statusChanged?()
        if reloadRequested {
            reloadRequested = false
            queueRead()
        }
    }

    func apply(_ assignment: Assignment, to gesture: Slot) {
        guard !writing, var edited = draft else { return }
        do {
            try edited.assign(assignment, to: gesture)
            draft = edited
            clearInfo()
            page = dirty ? .confirm : nil
        } catch { problem = error.localizedDescription }
    }

    func updateLamp(_ lamp: Lamp) {
        guard !writing else { return }
        draft?.lamp = lamp
        clearInfo()
    }

    func clearInfo() {
        message = nil
        problem = nil
        statusChanged?()
    }

    func discard() {
        guard !busy else { return }
        if !connected { current = nil }
        draft = current
        page = nil
        clearInfo()
    }

    func stage(_ preset: Preset) {
        guard let draft, !busy else { return }
        self.draft = preset.staged(on: draft)
        clearInfo()
    }

    func stage(_ snapshot: Snapshot) {
        guard let base = current, !busy else { return }
        do {
            draft = try base.applying(snapshot, slots: Snapshot.order)
            clearInfo()
        } catch { problem = error.localizedDescription }
    }

    func save(name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let draft, !title.isEmpty, title.count <= 32 else { return }
        guard title.rangeOfCharacter(from: .controlCharacters) == nil else {
            problem = tr("Use a single line for the name.")
            return
        }
        guard !profiles.contains(where: { $0.name.caseInsensitiveCompare(title) == .orderedSame }) else {
            problem = tr("This name is already in use. Try another name.")
            return
        }
        store([SavedProfile(name: title, state: draft)] + profiles)
    }

    func remove(_ profile: SavedProfile) { store(profiles.filter { $0.id != profile.id }) }

    private func store(_ updated: [SavedProfile]) {
        do {
            guard storageOK, try vault.profiles() == profiles else {
                loadLibrary()
                problem = tr("Saved profiles changed. Review them and try again.")
                return
            }
            try vault.replaceProfiles(updated)
            profiles = updated
            page = nil
            clearInfo()
            message = tr("Saved profiles updated")
        } catch { problem = tr("Could not save profiles. Check the available disk space.") }
    }

    func commit() {
        guard writable, page == .confirm, let original = current, let target = draft, let id = attachedID else {
            return
        }
        writing = true
        problem = nil
        message = nil
        let vault = vault
        worker.async { [weak self] in
            let result = Result {
                try KnobUSB.connect { link in
                    try Commit.perform(link, expecting: id, from: original, to: target) { snapshot in
                        try vault.captureBeforeWrite(snapshot, restoring: target)
                    }
                }
            }
            DispatchQueue.main.async { [weak self] in
                self?.finishCommit(result)
            }
        }
    }

    func finishCommit(_ result: Result<Snapshot, Error>) {
        writing = false
        switch result {
        case .success(let state):
            current = state
            draft = state
            lastRead = Date()
            message = tr("Settings written and verified")
        case .failure(let error):
            if ![DialError.reverted, .badDraft, .noBackup].contains(error as? DialError ?? .interrupted) {
                attachedID = nil
            }
            problem = error.localizedDescription
        }
        page = .result
        loadLibrary()
        endOperation()
    }
}
