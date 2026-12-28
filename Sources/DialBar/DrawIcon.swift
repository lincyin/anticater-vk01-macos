#if DEBUG
    import SwiftUI
    import AppKit

    @MainActor
    enum DrawIcon {
        struct Design: View {
            let size: CGFloat
            var body: some View {
                let edge = size * 0.805
                ZStack {
                    RoundedRectangle(cornerRadius: edge * 0.22, style: .continuous)
                        .fill(Color(red: 0.12, green: 0.14, blue: 0.18))
                        .frame(width: edge, height: edge)
                    Circle().strokeBorder(.white, lineWidth: edge * 0.066)
                        .frame(width: edge * 0.64, height: edge * 0.64)
                    Capsule().fill(.white)
                        .frame(width: edge * 0.072, height: edge * 0.235)
                        .offset(y: -edge * 0.086)
                        .rotationEffect(.degrees(40))
                }.frame(width: size, height: size)
            }
        }

        static func save() throws {
            let target = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                "DialBar.iconset")
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            for scale in [1, 2] {
                for pt in [16, 32, 128, 256, 512] {
                    let pixels = pt * scale
                    let view = ImageRenderer(content: Design(size: CGFloat(pixels)))
                    view.scale = 1
                    let name = "icon_\(pt)x\(pt)" + (scale == 2 ? "@2x" : "") + ".png"
                    guard let drawing = view.cgImage,
                        let png = NSBitmapImageRep(cgImage: drawing).representation(using: .png, properties: [:])
                    else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    try png.write(to: target.appendingPathComponent(name))
                }
            }
        }
    }
#endif
