#if DEBUG
    import AppKit
    import DialCore

    @MainActor
    enum MenuChecks {
        static func run(_ bar: BarController, sample: Snapshot) throws {
            let model = bar.model
            let menu = NSMenu()
            menu.autoenablesItems = false
            func populate() {
                bar.populate(menu)
                menu.update()
            }
            func submenu(_ name: String) throws -> NSMenu {
                guard
                    let sub = menu.items.first(where: {
                        $0.title.split(separator: "\t").first.map(String.init) == name
                    })?.submenu
                else {
                    print("missing submenu", name, menu.items.map(\.title))
                    throw DialError.malformed
                }
                return sub
            }
            func invoke(_ title: String, on parent: NSMenu) throws {
                let i = parent.indexOfItem(withTitle: title)
                guard i >= 0, let item = parent.item(at: i), item.isEnabled,
                    let selector = item.action, let target = item.target
                else {
                    print("missing command", title, parent.items.map(\.title))
                    throw DialError.malformed
                }
                guard NSApp.sendAction(selector, to: target, from: item) else {
                    print("send failed", title)
                    throw DialError.malformed
                }
            }
            populate()
            print("Native menu dimensions \(menu.size)")
            for item in menu.items where !item.isSeparatorItem {
                print(item.attributedTitle?.string ?? item.title, item.submenu?.numberOfItems ?? 0)
            }
            precondition(menu.size.width < 360 && menu.size.height < 480)
            for slot in Slot.displayOrder {
                let actions = try submenu(slot.label)
                let active = actions.items.filter { $0.state == .on }
                precondition(active.count == 1 && active[0].title == sample.action(slot).title)
                for media in MediaKey.allCases {
                    try invoke(media.title, on: actions)
                    precondition(model.draft?.action(slot) == .media(media))
                    precondition(model.current == sample)
                    model.discard()
                }
                for sequence in [false, true] {
                    try invoke(sequence ? tr("Key Sequence…") : tr("Shortcut…"), on: actions)
                    precondition(model.page == .edit(slot, sequence: sequence))
                    model.back()
                }
            }
            let presets = menu
            let top = menu.items.filter { $0.image != nil }
            precondition(top.map(\.title) == Preset.allCases.map(\.name))
            precondition(
                top.allSatisfy { $0.image?.isValid == true && $0.image?.isTemplate == true && $0.submenu == nil })
            precondition(top.filter { $0.state == .on }.map(\.title) == [Preset.everyday.name])
            precondition(Set(Preset.allCases.map(\.symbol)).count == 7)
            let more = try submenu(tr("More"))
            precondition(more.item(withTitle: tr("Save Current Profile…")) != nil)
            precondition(more.item(withTitle: tr("Restore Backup"))?.submenu != nil)
            for p in Preset.allCases {
                try invoke(p.name, on: presets)
                precondition(model.draft == p.staged(on: sample))
                precondition(model.current == sample)
                model.discard()
            }
            let light = try submenu(tr("Indicator"))
            try invoke(tr("Turn Indicator On"), on: light)
            precondition(model.draft?.lamp?.on == true && model.page == .confirm)
            model.discard()
            try invoke(tr("Color & Brightness…"), on: light)
            precondition(model.page == .light)
            model.back()
            try invoke(Preset.audio.name, on: presets)
            precondition(model.page == .confirm && model.pending.count == 3)
            model.back()
            populate()
            precondition(menu.items.filter { $0.state == .mixed && $0.image == nil }.count == 3)
            precondition(menu.item(withTitle: Preset.audio.name)?.state == .mixed)
            precondition(menu.item(withTitle: Preset.everyday.name)?.state == .on)
            try invoke(writeTitle(3), on: menu)
            precondition(model.page == .confirm && !model.writing)
            model.back()
            model.finishRead(.failure(DialError.offline), canSave: true)
            precondition(!model.connected && model.dirty && !model.writable)
            populate()
            precondition(menu.item(withTitle: writeTitle(3))?.isEnabled == false)
            model.finishRead(.success((100, sample)), canSave: true)
            precondition(model.dirty && model.writable && model.draft == Preset.audio.staged(on: sample))
            model.discard()
            precondition(model.current == model.draft && !model.dirty)
            model.finishRead(.failure(DialError.offline), canSave: true)
            populate()
            precondition(
                !menu.items.contains { $0.title.hasPrefix(tr("Turn Left")) }
                    && menu.item(withTitle: tr("Try Again")) != nil)
            precondition(menu.items.filter { $0.image != nil }.allSatisfy { !$0.isEnabled })
            model.finishRead(.success((42, sample)), canSave: true)
            model.apply(.keyboard([Stroke(29, [.command])]), to: .left)
            var external = sample
            external.lamp?.brightness = 70
            model.finishRead(.success((42, external)), canSave: true)
            precondition(model.draft?.lamp?.brightness == 70 && model.pending == [2] && model.page == nil)
            model.discard()
            // This controller uses a fixture vault under artifacts/ only.
            model.stage(.audio)
            let savedName = "Test " + UUID().uuidString.prefix(6)
            model.save(name: savedName)
            let profile = model.profiles.first!
            model.discard()
            populate()
            let custom = menu.item(withTitle: savedName)
            precondition(custom?.image?.isValid == true && custom?.submenu == nil)
            try invoke(savedName, on: menu)
            precondition(model.draft == profile.state && model.page == .confirm)
            model.discard()
            model.remove(profile)
            print("55 media selections, 10 editors, 7 profiles, light, review, stale draft and reconnection OK")
        }
    }
#endif
