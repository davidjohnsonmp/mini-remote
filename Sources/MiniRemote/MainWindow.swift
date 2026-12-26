import AppKit
import Combine
import MiniRemoteCore
import RoyalVNCKit
import SwiftUI

/// The single window: the sign-in form, or the mini's screen.
final class MainWindowController: NSWindowController, NSWindowDelegate {
    let session: Session
    private lazy var form = NSHostingView(rootView: ConnectView(session: session))
    private let screen = ScreenView()
    private var keyboard: KeyboardForwarder?
    private var subscriptions = Set<AnyCancellable>()

    init(session: Session) {
        self.session = session
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Mini Remote"
        window.minSize = NSSize(width: 540, height: 520)
        window.collectionBehavior = [.fullScreenPrimary]
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.contentView = form
        window.center()
        window.setFrameAutosaveName("Main")

        keyboard = KeyboardForwarder(window: window) { [weak session] in
            session?.phase == .connected ? session?.connection : nil
        }
        session.onScreen = { [weak self] connection, framebuffer in
            self?.show(connection, framebuffer)
        }
        session.$phase.removeDuplicates().sink { [weak self] phase in
            // @Published announces a change just before it is stored.
            DispatchQueue.main.async { self?.phaseChanged(to: phase) }
        }.store(in: &subscriptions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    private func show(_ connection: VNCConnection, _ framebuffer: VNCFramebuffer) {
        let view = VNCCAFramebufferView(frame: screen.bounds, framebuffer: framebuffer,
                                        connection: connection, connectionDelegate: session)
        screen.show(view)
        if window?.contentView === screen { window?.makeFirstResponder(view) }
    }

    private func phaseChanged(to phase: Session.Phase) {
        guard let window, session.phase == phase else { return }
        switch phase {
        case .idle:
            keyboard?.releaseSystemShortcuts()
            screen.clear()
            window.contentView = form
            window.title = "Mini Remote"
            if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        case .connecting:
            break
        case .connected:
            let isFirst = window.contentView !== screen
            window.contentView = screen
            window.title = "Mini Remote: \(Preferences.host)"
            if let remote = screen.remote { window.makeFirstResponder(remote) }
            if window.isKeyWindow { keyboard?.captureSystemShortcuts() }
            if isFirst, Preferences.fullScreen, !window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
            screen.message(isFirst ? "⌃⌥⌘F  leaves full screen      ⌃⌥⌘D  disconnects" : nil, for: 5)
        case .reconnecting(let attempt):
            keyboard?.releaseSystemShortcuts()
            screen.message("Connection lost. Reconnecting (attempt \(attempt))…      ⌃⌥⌘D  cancels")
        }
    }

    // MARK: Menu commands

    @objc func disconnectSession(_ sender: Any?) {
        keyboard?.releaseAllKeys()
        // Leaves the queue a moment to deliver those key releases.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.session.disconnect() }
    }

    @objc func reconnectSession(_ sender: Any?) { session.reconnect() }

    @objc func sendShortcut(_ sender: NSMenuItem) {
        guard session.phase == .connected, let shortcut = sender.representedObject as? RemoteShortcut else { return }
        session.connection?.press(shortcut.key, with: shortcut.modifiers)
    }

    @objc func typeClipboard(_ sender: Any?) {
        guard session.phase == .connected, let connection = session.connection,
              let text = NSPasteboard.general.string(forType: .string) else { return NSSound.beep() }
        if !connection.type(text) {
            NSSound.beep()
            screen.message("Only plain English text can be typed this way. Nothing was sent.", for: 4)
        }
    }

    // MARK: Window

    func window(_ window: NSWindow, willUseFullScreenPresentationOptions options: NSApplication.PresentationOptions = [])
        -> NSApplication.PresentationOptions {
        // Without this, moving to the top of the screen would drop this Mac's menu bar
        // over the mini's own menu bar.
        [.fullScreen, .hideMenuBar, .hideDock]
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if session.phase == .connected { keyboard?.captureSystemShortcuts() }
    }

    func windowDidResignKey(_ notification: Notification) {
        keyboard?.releaseAllKeys()
        keyboard?.releaseSystemShortcuts()
    }

    func windowWillClose(_ notification: Notification) { session.disconnect() }
}

/// Black surround with the mini's picture and, when needed, one line of text on top.
final class ScreenView: NSView {
    private(set) var remote: VNCCAFramebufferView?
    private let label = NSTextField(labelWithString: "")
    private let badge = NSVisualEffectView()
    private var hideWork: DispatchWorkItem?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        badge.material = .hudWindow
        badge.blendingMode = .withinWindow
        badge.state = .active
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 10
        badge.isHidden = true
        label.font = .systemFont(ofSize: 14, weight: .medium)
        badge.addSubview(label)
        addSubview(badge)
        badge.translatesAutoresizingMaskIntoConstraints = false
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            badge.centerXAnchor.constraint(equalTo: centerXAnchor),
            badge.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -48),
            label.leadingAnchor.constraint(equalTo: badge.leadingAnchor, constant: 18),
            label.trailingAnchor.constraint(equalTo: badge.trailingAnchor, constant: -18),
            label.topAnchor.constraint(equalTo: badge.topAnchor, constant: 11),
            label.bottomAnchor.constraint(equalTo: badge.bottomAnchor, constant: -11),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func show(_ view: VNCCAFramebufferView) {
        remote?.removeFromSuperview()
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view, positioned: .below, relativeTo: badge)
        remote = view
    }

    func clear() {
        remote?.removeFromSuperview()
        remote = nil
        message(nil)
    }

    func message(_ text: String?, for seconds: TimeInterval? = nil) {
        hideWork?.cancel()
        label.stringValue = text ?? ""
        badge.isHidden = text == nil
        guard text != nil, let seconds else { return }
        let work = DispatchWorkItem { [weak self] in self?.badge.isHidden = true }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
