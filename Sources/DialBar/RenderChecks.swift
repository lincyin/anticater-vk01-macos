#if DEBUG
    import AppKit
    import SwiftUI
    import DialCore

    /// Local, off-screen UI fixtures for development. Does not access HID or the user's profiles.
    @MainActor
    enum RenderChecks {
        static func run() {
            do {
                let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                    "artifacts")
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let vault = Vault(folder: dir.appendingPathComponent("sample"))
                let controller = BarController(vault: vault)
                let model = controller.model
                var data: [[UInt8]] = []
                for (slot, key) in zip(DialCore.Gesture.allCases, [0xea, 0xe2, 0xe9, 0x70, 0x6f] as [UInt8]) {
                    let input: [UInt8] = [3, 253, slot.rawValue, 1, 2, 0, 1, 0, 0, key]
                    data.append(input + [UInt8](repeating: 0, count: 54))
                }
                data.append([3, 253, 0, 6, 0, 255, 0, 100] + [UInt8](repeating: 0, count: 56))
                let sample = try Snapshot(packets: data)
                try vault.captureInitial(sample)
                func online() {
                    model.page = nil
                    model.finishRead(.success((42, sample)), canSave: true)
                    model.discard()
                }

                func render(_ name: String, dark: Bool = false) throws {
                    guard let page = model.page else { return }
                    let host = NSHostingView(
                        rootView: Panel(model: model, page: page, quit: {}).background(
                            Color(nsColor: .windowBackgroundColor)
                        ).environment(\.colorScheme, dark ? .dark : .light))
                    let frame = NSRect(origin: .zero, size: host.fittingSize)
                    let window = NSWindow(
                        contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    window.contentView = host
                    host.frame = frame
                    window.backgroundColor = .windowBackgroundColor
                    window.contentView?.layoutSubtreeIfNeeded()
                    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.075))
                    host.layoutSubtreeIfNeeded()
                    let rep = NSBitmapImageRep(
                        bitmapDataPlanes: nil, pixelsWide: Int(frame.width) * 2,
                        pixelsHigh: Int(frame.height) * 2,
                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    rep.size = frame.size
                    host.cacheDisplay(in: frame, to: rep)
                    try rep.representation(using: .png, properties: [:])?.write(
                        to: dir.appendingPathComponent(name + ".png"))
                    window.close()
                }

                online()
                try MenuChecks.run(controller, sample: sample)
                online()
                model.page = .light
                try render("lamp")
                try render("lamp-dark", dark: true)
                model.stage(.audio)
                model.page = .confirm
                try render("confirm")
                try render("confirm-dark", dark: true)
                model.page = .preview
                try render("preview")
                model.page = .about
                try render("info")
                model.page = .saveProfile
                try render("save")
                model.apply(.keyboard([Stroke(29, [.command])]), to: .left)
                model.page = .edit(.left, sequence: false)
                try render("keyboard")
                model.apply(.keyboard([Stroke(29, [.command]), Stroke(80, delay: 150)]), to: .left)
                model.page = .edit(.left, sequence: true)
                try render("macro")
                online()
                model.problem = DialError.interrupted.localizedDescription
                model.page = .result
                try render("error")
                print("Off-screen checks saved in \(dir.path)")
                exit(0)
            } catch {
                print(error)
                exit(1)
            }
        }
    }
#endif
