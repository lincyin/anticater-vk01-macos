import DialCore
import SwiftUI

// Refer to the State property wrapper explicitly. Some Command Line Tools
// SDKs expose a same-named macro without shipping the SwiftUI macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

struct Panel: View {
    @ObservedObject var model: DialModel
    let page: Subpage
    var quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch page {
            case .edit(let slot, let sequence):
                if let draft = model.draft {
                    ActionEditor(model: model, slot: slot, existing: draft.action(slot), sequence: sequence)
                } else {
                    Text(tr("Knob disconnected"))
                }
            case .light:
                if let light = model.draft?.lamp {
                    Lighting(model: model, lamp: light)
                } else {
                    Text(tr("Indicator settings are unavailable"))
                }
            case .preview: PreviewActions(model: model)
            case .about:
                Text(
                    "DialBar  \(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.1.1")"
                ).font(.headline)
                Text("ANTICATER VK-01  ·  Apple silicon")
                if let time = model.lastRead, model.connected {
                    Text(tr("USB connected. Last read at %@.", time.formatted(date: .omitted, time: .standard)))
                        .foregroundStyle(.secondary)
                } else {
                    Text(tr("Connect the knob with a USB data cable.")).foregroundStyle(.secondary)
                }
                Text(tr("DialBar saves settings on the knob. Profiles and backups stay on this Mac.")).font(
                    .callout
                ).foregroundStyle(.secondary)
                CloseLine(model: model)
            case .confirm:
                Review(model: model)
            case .saveProfile:
                SaveProfile(model: model)
            case .deleteProfile(let profile):
                Text(tr("Delete “%@”?", profile.name)).font(.headline)
                Text(tr("This removes the saved profile from this Mac. The knob keeps its settings."))
                if let message = model.problem { Text(message).foregroundStyle(.red) }
                HStack {
                    Spacer()
                    Button(tr("Cancel")) { model.back() }
                    Button(tr("Delete"), role: .destructive) { model.remove(profile) }
                }
            case .quit:
                Text(tr("Discard pending changes?")).font(.headline)
                Text(tr("The knob and your saved profiles will keep their current settings.")).foregroundStyle(
                    .secondary)
                HStack {
                    Spacer()
                    Button(tr("Cancel")) { model.back() }
                    Button(tr("Discard and Quit"), role: .destructive, action: quit)
                }
            case .result:
                Text(model.problem ?? model.message ?? tr("Settings updated")).fixedSize(
                    horizontal: false, vertical: true)
                CloseLine(model: model)
            }
        }
        .controlSize(.regular)
        .frame(width: InterfaceLanguage.current == .english ? 316 : 270, alignment: .leading)
        .padding(16)
        .fixedSize(horizontal: true, vertical: true)
        .onExitCommand {
            if model.captureKeys { model.captureKeys = false } else if !model.writing { model.back() }
        }
    }
}

struct CloseLine: View {
    @ObservedObject var model: DialModel
    var body: some View {
        HStack {
            Spacer()
            Button(tr("Done")) { model.back() }.keyboardShortcut(.defaultAction)
        }
    }
}

struct SaveProfile: View {
    @ObservedObject var model: DialModel
    @ViewState private var name = ""
    @FocusState private var editing: Bool
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { (1...32).contains(trimmed.count) && model.draft != nil }
    var body: some View {
        Text(tr("Save Current Profile")).font(.headline)
        TextField(tr("Profile name"), text: $name).textFieldStyle(.roundedBorder).focused($editing)
            .onAppear { editing = true }
            .onSubmit { if valid { model.save(name: trimmed) } }
        if trimmed.count > 32 {
            Text(tr("Use no more than 32 characters.")).foregroundStyle(.red)
        } else if let error = model.problem {
            Text(error).foregroundStyle(.red)
        } else {
            Text(tr("Save all five gestures and the indicator settings on this Mac.")).font(.callout)
                .foregroundStyle(.secondary)
        }
        HStack {
            Spacer()
            Button(tr("Cancel")) { model.back() }
            Button(tr("Save")) { model.save(name: trimmed) }.keyboardShortcut(.defaultAction).disabled(!valid)
        }
    }
}

struct Review: View {
    @ObservedObject var model: DialModel
    var body: some View {
        Text(model.selectedName + (model.dirty ? " · " + tr("Pending Changes") : "")).font(.headline).lineLimit(1)
        if let original = model.current, let target = model.draft {
            let order = Slot.displayOrder.map(\.rawValue) + [UInt8(0)]
            let keys = order.filter { model.pending.contains($0) }
            let expanded = keys.contains { key in
                guard let slot = Slot(rawValue: key) else { return true }
                return original.action(slot).detail.count > 12 || target.action(slot).detail.count > 12
            }
            let rows = VStack(alignment: .leading, spacing: 9) {
                ForEach(keys, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Slot(rawValue: key)?.label ?? tr("Indicator"))
                            .frame(width: InterfaceLanguage.current == .english ? 110 : 57, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name(original, key)).foregroundStyle(.secondary).font(.callout)
                            Text("→ " + name(target, key))
                        }.fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
            }
            if expanded
                && (keys.count > 4
                    || keys.contains(where: { name(target, $0).count > 50 || name(original, $0).count > 50 }))
            {
                ScrollView { rows }.frame(height: 244)
            } else {
                rows
            }
        }
        if model.writing {
            HStack {
                ProgressView().controlSize(.small)
                Text(tr("Writing and verifying. Keep the knob connected."))
            }
        } else {
            if !model.connected { Text(tr("Reconnect the USB data cable.")).foregroundStyle(.secondary) }
            HStack {
                Button(InterfaceLanguage.current == .english ? tr("Discard") : tr("Discard Changes")) {
                    model.discard()
                }.disabled(model.busy)
                Spacer()
                Button(tr("Later")) { model.back() }.help(tr("Keep this draft and continue editing later"))
                Button(tr("Write to Knob")) { model.commit() }.buttonStyle(.borderedProminent).disabled(
                    !model.writable)
            }
        }
    }

    func name(_ state: Snapshot, _ index: UInt8) -> String {
        if let slot = Slot(rawValue: index) { return state.action(slot).detail }
        guard let lamp = state.lamp else { return tr("Unavailable") }
        return (lamp.on ? tr("On") : tr("Off")) + "  \(lamp.hex)  \(lamp.brightness)%"
    }
}
