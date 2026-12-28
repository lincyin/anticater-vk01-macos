import DialCore
import SwiftUI

struct ActionEditor: View {
    @ObservedObject var model: DialModel
    let slot: Slot
    let sequence: Bool
    @ViewState private var strokes: [Stroke]
    @ViewState private var selected = 0
    @StateObject private var recorder = KeyCapture()
    @FocusState private var delayFocused: Bool

    init(model: DialModel, slot: Slot, existing: Assignment, sequence: Bool) {
        self.model = model
        self.slot = slot
        self.sequence = sequence
        var list = [Stroke(44)]
        if case .keyboard(let values) = existing, let first = values.first {
            list = sequence ? values : [Stroke(first.code, first.modifiers)]
        }
        _strokes = State(initialValue: list)
    }

    private var slots: Int { strokes.reduce(0) { $0 + $1.size } }
    private var value: Assignment { .keyboard(strokes) }
    private var active: Stroke {
        get { strokes[min(selected, strokes.count - 1)] }
        nonmutating set { strokes[min(selected, strokes.count - 1)] = newValue }
    }

    var body: some View {
        Text(slot.label + (sequence ? " · " + tr("Key Sequence") : " · " + tr("Shortcut"))).font(.headline)
        if sequence { timeline }
        HStack {
            Text(model.captureKeys ? tr("Press a shortcut…") : active.title).font(
                .system(size: 16, weight: .medium)
            )
            .lineLimit(1).minimumScaleFactor(0.75)
            Spacer()
            Button(model.captureKeys ? tr("Stop Recording") : tr("Record Shortcut")) { record() }
        }
        HStack(spacing: 5) {
            ForEach(DialCore.Modifier.primary, id: \.self) { modifier in
                Toggle(
                    isOn: Binding(
                        get: { active.modifiers.contains(modifier) },
                        set: { on in
                            var modifiers = active.modifiers
                            if on && modifiers.count < 4 { modifiers.append(modifier) }
                            if !on { modifiers.removeAll { $0 == modifier } }
                            active.modifiers =
                                (DialCore.Modifier.primary + [
                                    .rightControl, .rightOption, .rightShift, .rightCommand,
                                ])
                                .filter { modifiers.contains($0) }
                        })
                ) { Text(modifier.glyph).frame(minWidth: 15) }
                .toggleStyle(.button).help(modifier.title).accessibilityLabel(modifier.title)
            }
            Spacer(minLength: 0)
            Menu {
                ForEach(KeyNames.sections.indices, id: \.self) { index in
                    Menu(KeyNames.sections[index].0) {
                        ForEach(KeyNames.sections[index].1, id: \.self) { usage in
                            Button(KeyNames.names[usage] ?? "?") { active.code = usage }
                        }
                    }
                }
            } label: {
                Text(KeyNames.names[active.code] ?? tr("Choose a Key"))
            }
            .frame(width: InterfaceLanguage.current == .english ? 134 : 90).accessibilityLabel(tr("Key"))
        }.disabled(model.captureKeys)
        if sequence {
            HStack(spacing: 6) {
                Text(tr("Delay Before Step"))
                Spacer()
                TextField(
                    tr("ms"),
                    value: Binding(get: { active.delay }, set: { active.delay = max(0, min(60000, $0)) }),
                    format: .number.grouping(.never)
                )
                .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).frame(width: 64)
                .monospacedDigit().focused($delayFocused).accessibilityLabel(tr("Delay in milliseconds"))
                Stepper(
                    tr("Adjust Delay"), value: Binding(get: { active.delay }, set: { active.delay = $0 }),
                    in: 0...60000,
                    step: 50
                )
                .labelsHidden()
                Text(tr("ms")).foregroundStyle(.secondary)
            }.disabled(model.captureKeys)
        }
        if let issue = recorder.error {
            Text(issue).foregroundStyle(.secondary)
        } else if value.body == nil {
            Text(tr("Use up to 18 steps and 19 keys, including modifiers.")).foregroundStyle(.red)
        }
        Divider()
        HStack {
            if sequence { Text(tr("%ld / 19 keys", slots)).font(.callout).foregroundStyle(.secondary) }
            Spacer()
            Button(tr("Cancel")) {
                stopRecording()
                model.back()
            }
            Button(tr("Review Changes")) {
                delayFocused = false
                model.apply(value, to: slot)
            }.buttonStyle(.borderedProminent).disabled(value.body == nil || model.captureKeys)
        }
        .onChange(of: model.captureKeys) { _, recording in if !recording { recorder.stop() } }
        .onDisappear { stopRecording() }
    }

    private var timeline: some View {
        HStack(spacing: 4) {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(strokes.indices, id: \.self) { i in
                            Button(strokes[i].title) {
                                delayFocused = false
                                selected = i
                            }
                            .buttonStyle(.bordered).tint(selected == i ? Color.accentColor : nil)
                            .id(i).accessibilityLabel(tr("Step %ld, %@", i + 1, strokes[i].title))
                            .accessibilityAddTraits(i == selected ? .isSelected : [])
                        }
                    }.padding(.vertical, 3).padding(.horizontal, 1)
                }
                .onChange(of: selected) { _, index in reader.scrollTo(index, anchor: .center) }
            }
            Button {
                delayFocused = false
                let index = selected
                selected = max(0, selected - 1)
                strokes.remove(at: index)
            } label: {
                Image(systemName: "minus")
            }
            .disabled(strokes.count <= 1).accessibilityLabel(tr("Remove Selected Step"))
            Button {
                delayFocused = false
                strokes.append(Stroke(44, delay: 100))
                selected = strokes.count - 1
            } label: {
                Image(systemName: "plus")
            }
            .disabled(strokes.count >= 18 || slots >= 19).accessibilityLabel(tr("Add Step"))
        }.frame(height: 32).disabled(model.captureKeys)
    }

    private func record() {
        delayFocused = false
        if model.captureKeys {
            stopRecording()
            return
        }
        model.captureKeys = true
        recorder.begin { recorded in
            if var recorded {
                recorded.delay = active.delay
                active = recorded
            }
            model.captureKeys = false
        }
    }
    private func stopRecording() {
        model.captureKeys = false
        recorder.stop()
    }
}
