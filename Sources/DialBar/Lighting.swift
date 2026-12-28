import DialCore
import SwiftUI

struct Lighting: View {
    @ObservedObject var model: DialModel
    @ViewState var lamp: Lamp
    @ViewState private var precise = false
    private let colors: [(String, UInt8, UInt8, UInt8)] = [
        (tr("Red"), 255, 36, 24), (tr("Orange"), 255, 111, 0), (tr("Yellow"), 255, 204, 0),
        (tr("Green"), 0, 255, 0),
        (tr("Cyan"), 0, 217, 202), (tr("Blue"), 28, 103, 255), (tr("Purple"), 158, 63, 255),
        (tr("White"), 255, 255, 255),
    ]
    var body: some View {
        HStack {
            Text(tr("Indicator")).font(.headline)
            Spacer()
            Toggle(tr("Indicator Power"), isOn: $lamp.on).toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
        channel(tr("Brightness"), \.brightness, max: 100)
        HStack(spacing: 0) {
            ForEach(colors.indices, id: \.self) { i in
                let (title, r, g, b) = colors[i]
                let chosen = (lamp.red, lamp.green, lamp.blue) == (r, g, b)
                Button {
                    lamp.red = r
                    lamp.green = g
                    lamp.blue = b
                } label: {
                    Circle().fill(
                        Color(
                            .sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1
                        )
                    )
                    .frame(width: 20, height: 20)
                    .overlay(Circle().strokeBorder(.black.opacity(0.1), lineWidth: 0.6))
                    .overlay {
                        if chosen { Circle().strokeBorder(.primary, lineWidth: 1.5).frame(width: 26, height: 26) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(chosen ? .isSelected : [])
                    .help(title)
            }
        }
        DisclosureGroup(isExpanded: $precise) {
            VStack(spacing: 8) {
                channel(tr("Red"), \.red)
                channel(tr("Green"), \.green)
                channel(tr("Blue"), \.blue)
            }.padding(.top, 6)
        } label: {
            Text("RGB  " + lamp.hex).monospacedDigit().font(.callout).foregroundStyle(.secondary)
        }
        if lamp.on && lamp.brightness == 0 {
            Text(tr("The indicator stays dark at zero brightness.")).font(.callout).foregroundStyle(.secondary)
        }
        HStack {
            Spacer()
            Button(tr("Cancel")) { model.back() }
            Button(tr("Review Changes")) {
                model.updateLamp(lamp)
                model.page = model.dirty ? .confirm : nil
            }.keyboardShortcut(.defaultAction).disabled(model.draft?.lamp == lamp || !model.connected)
        }
    }

    private func channel(_ title: String, _ key: WritableKeyPath<Lamp, UInt8>, max: Double = 255) -> some View {
        HStack(spacing: 8) {
            Text(title).frame(width: InterfaceLanguage.current == .english ? 72 : 28, alignment: .leading)
            Slider(
                value: Binding(
                    get: { Double(lamp[keyPath: key]) },
                    set: { lamp[keyPath: key] = UInt8(clamping: Int($0.rounded())) }), in: 0...max
            )
            .accessibilityLabel(title)
            Text("\(lamp[keyPath:key])" + (max == 100 ? "%" : ""))
                .frame(width: 44, alignment: .trailing).monospacedDigit()
        }
    }
}
