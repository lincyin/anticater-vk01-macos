import AppKit
import DialCore

typealias Slot = DialCore.Gesture

extension Preset {
    var symbol: String {
        switch self {
        case .everyday: "speaker.wave.2"
        case .audio: "music.note"
        case .reading: "book"
        case .browser: "globe"
        case .video: "film"
        case .drawing: "paintbrush"
        case .slides: "play.rectangle"
        }
    }
}

@MainActor
private final class Command: NSMenuItem {
    private let run: @MainActor () -> Void
    init(_ title: String, key: String, perform: @escaping @MainActor () -> Void) {
        run = perform
        super.init(title: title, action: #selector(invoke), keyEquivalent: key)
        target = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { run() }
}

@MainActor
extension NSMenu {
    @discardableResult
    fileprivate func command(
        _ title: String, _ key: String = "", checked: Bool = false, enabled: Bool = true,
        _ body: @escaping @MainActor () -> Void
    ) -> NSMenuItem {
        let item = Command(title, key: key, perform: body)
        item.state = checked ? .on : .off
        item.isEnabled = enabled
        addItem(item)
        return item
    }

    @discardableResult
    fileprivate func profile(
        _ title: String, symbol: String, applied: Bool, pending: Bool, enabled: Bool,
        _ action: @escaping @MainActor () -> Void
    ) -> NSMenuItem {
        let item = command(title, enabled: enabled, action)
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            .applying(.preferringMonochrome())
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        item.image?.isTemplate = true
        if applied {
            item.state = .on
            item.setAccessibilityHelp(tr("Current settings on the knob"))
        } else if pending {
            item.state = .mixed
            item.setAccessibilityHelp(tr("Pending profile"))
        }
        return item
    }

    fileprivate func branch(_ title: String, detail: String? = nil, changed: Bool = false) -> NSMenu {
        let menu = NSMenu(title: title)
        menu.autoenablesItems = false
        let item = addItem(withTitle: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        guard let detail else { return menu }
        let font = NSFont.menuFont(ofSize: 0)
        let style = NSMutableParagraphStyle()
        style.tabStops = [
            NSTextTab(textAlignment: .right, location: InterfaceLanguage.current == .english ? 240 : 174)
        ]
        let label = title + "\t" + detail
        let text = NSMutableAttributedString(string: label, attributes: [.paragraphStyle: style, .font: font])
        text.addAttribute(
            .foregroundColor, value: changed ? NSColor.controlAccentColor : NSColor.secondaryLabelColor,
            range: (label as NSString).range(of: detail, options: .backwards))
        item.attributedTitle = text
        item.setAccessibilityLabel(changed ? tr("%@, %@, pending", title, detail) : tr("%@, %@", title, detail))
        if changed { item.state = .mixed }
        return menu
    }

    fileprivate func line() { addItem(.separator()) }
}

extension BarController {
    func populate(_ menu: NSMenu) {
        let m = model
        menu.removeAllItems()
        menu.minimumWidth = 215
        let info =
            m.writing
            ? tr("Writing…") : m.loading ? tr("Reading…") : m.connected ? tr("Connected") : tr("Disconnected")
        menu.addItem(.sectionHeader(title: "VK-01  ·  " + info))
        if m.problem != nil {
            menu.command(tr("View Connection Details…")) { m.page = .result }
        }
        addProfiles(to: menu)
        menu.line()
        if let draft = m.draft {
            for slot in Slot.displayOrder {
                let action = draft.action(slot)
                let value = shortLabel(action)
                let sub = menu.branch(slot.label, detail: value, changed: m.pending.contains(slot.rawValue))
                addActions(to: sub, for: slot, current: action)
            }
            menu.line()
            if let lamp = draft.lamp {
                let light = menu.branch(
                    tr("Indicator"), detail: lamp.on ? "\(lamp.brightness)%" : tr("Off"),
                    changed: m.pending.contains(0))
                light.command(lamp.on ? tr("Turn Indicator Off") : tr("Turn Indicator On"), enabled: !m.busy) {
                    guard var next = m.draft?.lamp else { return }
                    next.on.toggle()
                    m.updateLamp(next)
                    m.page = m.dirty ? .confirm : nil
                }
                light.command(tr("Color & Brightness…"), enabled: !m.busy) { m.page = .light }
            }
            if m.dirty {
                menu.line()
                menu.command(writeTitle(m.pending.count), enabled: m.writable) { m.page = .confirm }
                menu.command(tr("Discard Changes"), "z", enabled: !m.busy) { m.discard() }
            }
        } else {
            menu.command(tr("Connect with a USB Data Cable"), enabled: false) {}
            menu.command(tr("Try Again"), "r", enabled: !m.busy) { m.refresh() }
        }
        menu.line()
        let more = menu.branch(tr("More"))
        if m.draft != nil {
            addProfileManagement(to: more)
            more.line()
            more.command(tr("Preview Actions…"), enabled: !m.busy) { m.page = .preview }
            more.command(tr("Read Again"), "r", enabled: !m.busy) { m.refresh() }
            more.line()
        }
        more.command(tr("About DialBar…")) { m.page = .about }
        more.command(tr("Quit DialBar"), "q", enabled: !m.writing) { NSApp.terminate(nil) }
    }

    private func compactName(_ name: String) -> String {
        var value = name
        while (value as NSString).size(withAttributes: [.font: NSFont.menuFont(ofSize: 0)]).width > 185,
            !value.isEmpty
        {
            value.removeLast()
        }
        return value == name ? name : value + "…"
    }

    private func shortLabel(_ action: Assignment) -> String {
        switch action {
        case .media(.dim): return tr("Dim Display")
        case .media(.brighten): return tr("Brighten Display")
        case .media(.mute): return tr("Mute")
        default:
            let label = action.title
            if (label as NSString).size(withAttributes: [.font: NSFont.menuFont(ofSize: 0)]).width
                > (InterfaceLanguage.current == .english ? 114 : 100)
            {
                return tr("Custom Shortcut")
            }
            return label
        }
    }

    private func addProfiles(to menu: NSMenu) {
        let m = model
        let canSelect = m.connected && !m.busy && m.draft != nil
        let applied = m.profiles.first { $0.state == m.current }
        let pending = m.profiles.first { $0.state == m.draft }
        let currentPreset = m.current.flatMap { snapshot in Preset.allCases.first { $0.matches(snapshot) } }
        let nextPreset = m.currentPreset
        for option in Preset.allCases {
            let row = menu.profile(
                option.name, symbol: option.symbol, applied: applied == nil && option == currentPreset,
                pending: m.dirty && pending == nil && option == nextPreset, enabled: canSelect
            ) {
                m.stage(option)
                m.page = m.dirty ? .confirm : nil
            }
            row.toolTip = option.summary
        }
        if !m.profiles.isEmpty {
            menu.line()
            for profile in m.profiles {
                let row = menu.profile(
                    compactName(profile.name), symbol: "bookmark", applied: profile.id == applied?.id,
                    pending: m.dirty && profile.id == pending?.id, enabled: canSelect
                ) {
                    m.stage(profile.state)
                    m.page = m.problem != nil ? .result : (m.dirty ? .confirm : nil)
                }
                row.toolTip = profile.name
                row.setAccessibilityLabel(profile.name)
            }
        }
    }

    private func addProfileManagement(to menu: NSMenu) {
        let m = model
        menu.command(tr("Save Current Profile…"), enabled: !m.busy) { m.page = .saveProfile }
        if !m.profiles.isEmpty {
            let delete = menu.branch(tr("Delete Profile"))
            for profile in m.profiles {
                delete.command(profile.name + "…", enabled: !m.busy) { m.page = .deleteProfile(profile) }
            }
        }
        if m.initial != nil || m.previous != nil || m.earlier != nil {
            let restore = menu.branch(tr("Restore Backup"))
            if let previous = m.previous {
                restore.command(tr("Before Last Write"), enabled: !m.busy) {
                    m.stage(previous)
                    m.page = m.problem != nil ? .result : (m.dirty ? .confirm : nil)
                }
            }
            if let earlier = m.earlier {
                restore.command(tr("Earlier Backup"), enabled: !m.busy) {
                    m.stage(earlier)
                    m.page = m.problem != nil ? .result : (m.dirty ? .confirm : nil)
                }
            }
            if let initial = m.initial {
                restore.command(tr("First Connection"), enabled: !m.busy) {
                    m.stage(initial)
                    m.page = m.problem != nil ? .result : (m.dirty ? .confirm : nil)
                }
            }
        }
    }

    private func addActions(to menu: NSMenu, for slot: Slot, current: Assignment) {
        let m = model
        func add(_ choice: Assignment) {
            menu.command(choice.title, checked: choice == current, enabled: !m.busy) { m.apply(choice, to: slot) }
        }
        for key in [MediaKey.volumeDown, .volumeUp, .mute, .dim, .brighten] { add(.media(key)) }
        menu.line()
        for key in [MediaKey.previous, .playPause, .next, .rewind, .forward, .stop] { add(.media(key)) }
        menu.line()
        add(.click)
        var isKey = false
        var isSequence = false
        if case .keyboard(let keys) = current {
            isSequence = keys.count > 1 || keys.first?.delay != 0
            isKey = !isSequence
        }
        menu.command(tr("Shortcut…"), checked: isKey, enabled: !m.busy) { m.page = .edit(slot, sequence: false) }
        menu.command(tr("Key Sequence…"), checked: isSequence, enabled: !m.busy) {
            m.page = .edit(slot, sequence: true)
        }
    }
}
