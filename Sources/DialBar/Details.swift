import DialCore
import SwiftUI

struct PreviewActions: View {
    @ObservedObject var model: DialModel
    @ViewState var slot: Slot = .press
    @ViewState var held = false

    var body: some View {
        Text(tr("Preview Actions")).font(.headline)
        if let state = model.draft {
            HStack {
                Button(tr("Turn Left")) { slot = held ? .heldLeft : .left }
                Button(tr("Press")) { slot = .press }
                Button(tr("Turn Right")) { slot = held ? .heldRight : .right }
                Spacer()
                Toggle(tr("Hold"), isOn: $held)
            }
            .onChange(of: held) { _, value in
                if slot == .left || slot == .heldLeft { slot = value ? .heldLeft : .left }
                if slot == .right || slot == .heldRight { slot = value ? .heldRight : .right }
            }
            Divider()
            HStack {
                Text(slot.label).foregroundStyle(.secondary)
                Spacer()
                Text(state.action(slot).title)
            }
            HStack {
                Text(tr("Preview only. No keys are sent.")).foregroundStyle(.secondary).font(.callout)
                Spacer()
                Button(tr("Done")) { model.back() }
            }
        } else {
            Text(tr("Connect the knob first."))
        }
    }
}
