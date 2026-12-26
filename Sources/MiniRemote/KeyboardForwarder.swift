import AppKit
import Carbon
import MiniRemoteCore
import RoyalVNCKit

/// Sends every key press in the session window to the mini.
/// Shortcuts that hold ⌃⌥⌘ together stay on this Mac: they are the app's own commands.
final class KeyboardForwarder {
    static let localModifiers: NSEvent.ModifierFlags = [.control, .option, .command]

    private weak var window: NSWindow?
    private let connection: () -> VNCConnection?
    private var modifiers = ModifierTracker()
    private var pressed: [UInt16: VNCKeyCode] = [:]
    private var monitor: Any?
    private var hotKeyMode: UnsafeMutableRawPointer?

    init(window: NSWindow, connection: @escaping () -> VNCConnection?) {
        self.window = window
        self.connection = connection
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        releaseSystemShortcuts()
    }

    /// While active, ⌘Tab, ⌘Space and similar reach the app instead of this Mac.
    /// macOS only honours this once Accessibility access has been granted.
    func captureSystemShortcuts() {
        guard hotKeyMode == nil, Preferences.systemShortcuts, AXIsProcessTrusted() else { return }
        hotKeyMode = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled))
    }

    func releaseSystemShortcuts() {
        if let hotKeyMode { PopSymbolicHotKeyMode(hotKeyMode) }
        hotKeyMode = nil
    }

    /// Lets go of everything, so that no key stays pressed on the mini.
    func releaseAllKeys() {
        let connection = connection()
        pressed.values.forEach { connection?.keyUp($0) }
        pressed.removeAll()
        send(modifiers.releaseAll())
    }

    private func send(_ changes: [ModifierTracker.Change]) {
        guard let connection = connection() else { return }
        for change in changes {
            change.isDown ? connection.keyDown(change.key) : connection.keyUp(change.key)
        }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let window, window.isKeyWindow, event.window === window || event.window == nil,
              let connection = connection() else { return event }

        if event.type != .flagsChanged, event.modifierFlags.isSuperset(of: Self.localModifiers) {
            if event.type == .keyDown { releaseAllKeys() }
            return event
        }
        send(modifiers.update(flags: event.modifierFlags.rawValue))

        switch event.type {
        case .keyDown:
            let key = KeyTranslator.key(forKeyCode: event.keyCode,
                                        shift: event.modifierFlags.contains(.shift),
                                        capsLock: event.modifierFlags.contains(.capsLock))
            guard let key else { break }
            connection.keyDown(key)
            if event.modifierFlags.contains(.command) {
                // macOS does not reliably report the release of a key while ⌘ is held.
                connection.keyUp(key)
            } else {
                pressed[event.keyCode] = key
            }
        case .keyUp:
            if let key = pressed.removeValue(forKey: event.keyCode) { connection.keyUp(key) }
        default:
            break
        }
        return nil
    }
}
