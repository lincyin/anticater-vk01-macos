import AppKit
import Combine
import DialCore
import SwiftUI

@main
@MainActor
enum DialBar {
    static func main() {
        if CommandLine.arguments.contains("--check") {
            do {
                let state = try KnobUSB.connect { try $0.read() }
                print(
                    "VK-01 USB 05AC:022C · 5 actions · light "
                        + (state.lamp == nil ? "not available" : "available")
                )
                exit(0)
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(1)
            }
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = BarController()
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }
}

@MainActor
final class BarController: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSMenuDelegate {
    let model: DialModel
    init(vault: Vault = Vault()) {
        model = DialModel(vault: vault)
        super.init()
    }
    private var item: NSStatusItem!
    private let menu = NSMenu()
    private let popover = NSPopover()
    private var watcher: PresenceWatcher?
    private var wakeToken: NSObjectProtocol?
    private var localeToken: NSObjectProtocol?
    private var observer: AnyCancellable?
    private var allowQuit = false
    private var ready = false
    private var menuOpen = false
    private var showOnRead = CommandLine.arguments.contains("--show")

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
            if CommandLine.arguments.contains("--draw-icon") {
                do {
                    try DrawIcon.save()
                    exit(0)
                } catch {
                    print(error)
                    exit(1)
                }
            }
            if CommandLine.arguments.contains("--render-checks") {
                RenderChecks.run()
                return
            }
        #endif
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "DialBar"
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "dial.medium", accessibilityDescription: "DialBar")
            button.imagePosition = .imageOnly
        }
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = false
        model.statusChanged = { [weak self] in self?.syncStatus() }
        syncStatus()
        observer = model.$page.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
            self?.showCurrentPage()
        }
        watcher = PresenceWatcher { [weak model] in model?.queueRead() }
        watcher?.start()
        wakeToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil, queue: .main
        ) { [weak model] _ in
            Task { @MainActor in model?.queueRead() }
        }
        localeToken = NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncStatus()
                self?.model.objectWillChange.send()
            }
        }
        model.queueRead()
        ready = true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        populate(menu)
    }
    func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
    func menuDidClose(_ menu: NSMenu) { menuOpen = false }

    private func syncStatus() {
        item.button?.setAccessibilityLabel(tr("DialBar Knob Settings"))
        let state = model.connected ? tr("USB Connected") : tr("Waiting for USB")
        item.button?.toolTip = "DialBar · VK-01 · " + state + (model.dirty ? " · " + tr("Unsaved Changes") : "")
        item.button?.setAccessibilityValue(state)
        #if DEBUG
            if showOnRead && !model.busy && model.lastRead != nil,
                let key = ProcessInfo.processInfo.environment["DIALBAR_PREVIEW"]
            {
                showOnRead = false
                switch key {
                case "lighting": model.page = .light
                case "keyboard": model.page = .edit(.press, sequence: false)
                case "preview": model.page = .preview
                default: model.page = .about
                }
                return
            }
        #endif
        if showOnRead && !model.busy && model.lastRead != nil {
            showOnRead = false
            revealMenu()
        }
    }

    private func revealMenu() {
        // AppKit enters a tracking run loop while a menu is presented. Do not hold
        // the main dispatch queue for the whole interaction.
        RunLoop.main.perform { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.popover.isShown, !self.menuOpen else { return }
                self.item.button?.performClick(nil)
            }
        }
    }

    private func showCurrentPage() {
        guard let button = item.button, let page = model.page else {
            if popover.isShown { popover.performClose(nil) }
            return
        }
        let panel = Panel(model: model, page: page, quit: { [weak self] in self?.quitConfirmed() })
        let host: NSHostingController<Panel>
        if let visible = popover.contentViewController as? NSHostingController<Panel>, popover.isShown {
            visible.rootView = panel
            host = visible
        } else {
            host = NSHostingController(rootView: panel)
            popover.contentViewController = host
        }
        host.sizingOptions = [.preferredContentSize]
        host.preferredContentSize = host.view.fittingSize
        popover.contentSize = host.preferredContentSize
        if !popover.isShown {
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        host.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        model.captureKeys = false
        if !model.writing { model.page = nil }
        popover.contentViewController = nil
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        #if DEBUG
            if ProcessInfo.processInfo.environment["DIALBAR_PREVIEW"] != nil { return true }
        #endif
        if ready && !popover.isShown && !menuOpen { revealMenu() }
        return true
    }

    private func quitConfirmed() {
        allowQuit = true
        NSApp.terminate(nil)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.writing { return .terminateCancel }
        if !allowQuit && model.dirty {
            model.page = .quit
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        watcher?.stop()
        if let localeToken { NotificationCenter.default.removeObserver(localeToken) }
        if let wakeToken { NSWorkspace.shared.notificationCenter.removeObserver(wakeToken) }
    }
}
