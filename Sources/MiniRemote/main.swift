import AppKit
import MiniRemoteCore
import RoyalVNCKit

final class RemoteShortcut: NSObject {
    let key: VNCKeyCode
    let modifiers: [VNCKeyCode]
    init(_ key: VNCKeyCode, _ modifiers: [VNCKeyCode]) {
        self.key = key
        self.modifiers = modifiers
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let session = Session()
    private lazy var controller = MainWindowController(session: session)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        // The old line is dead after this Mac has slept; do not wait for it to time out.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            if self?.session.phase == .connected { self?.session.reconnect() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { session.disconnect() }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String) -> NSMenu {
            let item = NSMenuItem()
            let menu = NSMenu(title: title)
            item.submenu = menu
            main.addItem(item)
            return menu
        }

        let app = add("Mini Remote")
        app.addItem(withTitle: "About Mini Remote", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide Mini Remote", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit Mini Remote", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = add("Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let mini = add("Mini")
        func command(_ title: String, _ key: String, _ action: Selector, target: AnyObject?, shortcut: RemoteShortcut? = nil) {
            let item = mini.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = KeyboardForwarder.localModifiers
            item.target = target
            item.representedObject = shortcut
        }
        command("Enter or Leave Full Screen", "f", #selector(NSWindow.toggleFullScreen(_:)), target: controller.window)
        command("Reconnect", "r", #selector(MainWindowController.reconnectSession(_:)), target: controller)
        command("Disconnect", "d", #selector(MainWindowController.disconnectSession(_:)), target: controller)
        mini.addItem(.separator())
        let send = #selector(MainWindowController.sendShortcut(_:))
        command("Switch Korean/English on Mini (⌃Space)", "k", send, target: controller, shortcut: .init(.space, [.control]))
        command("Open Spotlight on Mini (⌘Space)", "s", send, target: controller, shortcut: .init(.space, [.command]))
        command("Switch App on Mini (⌘Tab)", "t", send, target: controller, shortcut: .init(.tab, [.command]))
        command("Mission Control on Mini (⌃↑)", "m", send, target: controller, shortcut: .init(.upArrow, [.control]))
        command("Force Quit on Mini (⌥⌘Esc)", "e", send, target: controller, shortcut: .init(.escape, [.option, .command]))
        command("Lock Mini (⌃⌘Q)", "l", send, target: controller, shortcut: .init(VNCKeyCode(asciiCharacter: 0x71), [.control, .command]))
        mini.addItem(.separator())
        command("Type Clipboard Text on Mini", "v", #selector(MainWindowController.typeClipboard(_:)), target: controller)
        return main
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
