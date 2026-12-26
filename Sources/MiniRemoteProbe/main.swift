// Self-test against a real macOS Screen Sharing server on the same Mac.
// It signs in, checks the picture, then controls itself through the remote session:
// the pointer must move and the typed text must arrive in its own window.
//
// With RECEIVE=<file> it only shows its window and records the input that arrives.
//
// Usage: MINI_REMOTE_PASSWORD=… MiniRemoteProbe <host> <user> <24|16> <output.png>
import AppKit
import MiniRemoteCore
import RoyalVNCKit

final class Probe: NSObject, NSApplicationDelegate, VNCConnectionDelegate {
    let host: String, user: String, password: String, depth: VNCConnection.Settings.ColorDepth, output: URL
    var connection: VNCConnection!
    var attempt = 0
    var updates = 0
    var failures: [String] = []
    var received: [String] = []
    lazy var window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 700, height: 300),
                               styleMask: [.titled], backing: .buffered, defer: false)
    let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 700, height: 300))

    init(_ a: [String]) {
        host = a[1]; user = a[2]; depth = a[3] == "16" ? .depth16Bit : .depth24Bit
        output = URL(fileURLWithPath: a[4])
        password = ProcessInfo.processInfo.environment["MINI_REMOTE_PASSWORD"] ?? ""
    }

    func log(_ line: String) { print(line); fflush(stdout) }
    func check(_ ok: Bool, _ name: String) {
        log("\(ok ? "PASS" : "FAIL")  \(name)")
        if !ok { failures.append(name) }
    }
    func finish() -> Never { log(failures.isEmpty ? "ALL PASSED" : "FAILED: \(failures)"); exit(failures.isEmpty ? 0 : 1) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.font = .systemFont(ofSize: 24)
        window.contentView = text
        window.level = .floating
        if ProcessInfo.processInfo.environment["HOLD"] == nil {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(text)
            NSApp.activate(ignoringOtherApps: true)
        }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            let f = event.modifierFlags
            self?.received.append("\(f.contains(.control) ? "⌃" : "")\(f.contains(.option) ? "⌥" : "")\(f.contains(.shift) ? "⇧" : "")\(f.contains(.command) ? "⌘" : "")\(event.keyCode)")
            return event
        }
        if let file = ProcessInfo.processInfo.environment["RECEIVE"] { return receive(into: file) }
        open()
        let limit: TimeInterval = ProcessInfo.processInfo.environment["HOLD"] == nil ? 150 : 900
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { self.check(false, "finished in time"); self.finish() }
    }

    /// Plays the part of an app on the mini: writes down whatever input arrives.
    func receive(into file: String) {
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            let pointer = CGEvent(source: nil)?.location ?? .zero
            let report = "text=\(self.text.string)\nkeys=\(self.received)\npointer=\(pointer)\n"
            try? report.write(toFile: file, atomically: true, encoding: .utf8)
        }
    }

    func open() {
        connection = VNCConnection(settings: .init(
            isDebugLoggingEnabled: false, hostname: host, port: 5900, isShared: true, isScalingEnabled: true,
            useDisplayLink: false, inputMode: .forwardKeyboardShortcutsIfNotInUseLocally,
            isClipboardRedirectionEnabled: false, colorDepth: depth,
            frameEncodings: VNCFrameEncodingType.defaultFrameEncodings))
        connection.delegate = self
        connection.connect()
    }

    func connection(_ c: VNCConnection, stateDidChange state: VNCConnection.ConnectionState) {
        let status = state.status, error = state.error
        DispatchQueue.main.async { [self] in
            guard c === connection else { return }
            if status == .connected {
                check(true, "signed in with a Mac account")
                waitForPicture(until: Date() + 40)
            } else if status == .disconnected {
                log("disconnected: \(error.map { "\($0)" } ?? "no error")")
                if ReconnectPolicy.decide(error: error, wasConnected: false, attempt: attempt) == .retryNow {
                    attempt += 1
                    return open()
                }
                log("message shown to the user: \(ReconnectPolicy.message(for: error))")
                check(false, "stayed connected")
                finish()
            }
        }
    }

    func connection(_ c: VNCConnection, credentialFor type: VNCAuthenticationType, completion: @escaping (VNCCredential?) -> Void) {
        log("sign-in type offered: \(type)")
        completion(type == .appleRemoteDesktop ? VNCUsernamePasswordCredential(username: user, password: password) : nil)
    }
    func connection(_ c: VNCConnection, didCreateFramebuffer f: VNCFramebuffer) { log("screen: \(f.cgSize)") }
    func connection(_ c: VNCConnection, didResizeFramebuffer f: VNCFramebuffer) { log("screen resized: \(f.cgSize)") }
    func connection(_ c: VNCConnection, didUpdateFramebuffer f: VNCFramebuffer, x: UInt16, y: UInt16, width: UInt16, height: UInt16) {
        DispatchQueue.main.async { self.updates += 1 }
    }
    func connection(_ c: VNCConnection, didUpdateCursor cursor: VNCCursor) {}

    func distinctColours() -> Int {
        guard let image = connection.framebuffer?.cgImage else { return 0 }
        let bitmap = NSBitmapImageRep(cgImage: image)
        var colours = Set<UInt32>()
        for x in stride(from: 0, to: bitmap.pixelsWide, by: 7) {
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: 7) {
                var p = [Int](repeating: 0, count: 5)
                bitmap.getPixel(&p, atX: x, y: y)
                colours.insert(UInt32(p[0]) << 16 | UInt32(p[1]) << 8 | UInt32(p[2]))
            }
        }
        return colours.count
    }

    /// GitHub's Macs are slow, so look again until the picture is there or time is up.
    func waitForPicture(until deadline: Date) {
        if distinctColours() > 20 || Date() > deadline { return checkPicture() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.waitForPicture(until: deadline) }
    }

    func checkPicture() {
        guard let image = connection.framebuffer?.cgImage else { check(false, "picture received"); finish() }
        let bitmap = NSBitmapImageRep(cgImage: image)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: output)
        let colours = distinctColours()
        log("updates: \(updates), distinct colours: \(colours)")
        check(colours > 20, "picture is not blank")
        if ProcessInfo.processInfo.environment["HOLD"] != nil { return log("holding the session open") }
        checkPointer()
    }

    func checkPointer() {
        let size = connection.framebuffer!.cgSize
        let bounds = CGDisplayBounds(CGMainDisplayID())
        let target = CGPoint(x: 300, y: 240)
        connection.mouseMove(x: UInt16(target.x * size.width / bounds.width), y: UInt16(target.y * size.height / bounds.height))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
            let now = CGEvent(source: nil)?.location ?? .zero
            log("pointer: \(now), expected \(target)")
            check(abs(now.x - target.x) < 4 && abs(now.y - target.y) < 4, "pointer moves")
            checkTyping()
        }
    }

    func checkTyping() {
        let sample = "Order, Order! 100% (a_b) \"x\" \\ {~}"
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        connection.type(sample)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [self] in
            log("typed text arrived as: \(text.string)")
            check(text.string == sample, "typed text arrives unchanged")
            received.removeAll()
            connection.press(VNCKeyCode(asciiCharacter: 0x6a), with: [.command, .option])   // ⌥⌘J
            connection.press(.leftArrow, with: [.shift])
            connection.press(VNCKeyCode(asciiCharacter: 0x6b), with: [.control])            // ⌃K
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
                log("shortcuts arrived as: \(received)")
                check(received == ["⌥⌘38", "⇧123", "⌃40"], "shortcuts arrive with the right modifiers")
                finish()
            }
        }
    }
}

guard CommandLine.arguments.count == 5 else { print("usage: MiniRemoteProbe <host> <user> <24|16> <output.png>"); exit(2) }
let app = NSApplication.shared
let probe = Probe(CommandLine.arguments)
app.delegate = probe
app.setActivationPolicy(.regular)
app.run()
