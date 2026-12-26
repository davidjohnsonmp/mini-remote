import AppKit
import MiniRemoteCore
import RoyalVNCKit

/// One remote session: finds the mini, signs in, and reconnects when the line drops.
/// Everything here runs on the main thread; library callbacks are moved there first.
final class Session: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case connecting
        case connected
        case reconnecting(attempt: Int)
    }

    @Published private(set) var phase = Phase.idle
    @Published var errorMessage: String?

    private(set) var connection: VNCConnection?
    /// Called whenever there is a new picture to show (first connection or resolution change).
    var onScreen: ((VNCConnection, VNCFramebuffer) -> Void)?

    private var host = ""
    private var user = ""
    private var password = ""
    private var wasConnected = false
    private var attempt = 0
    /// Raised by every new attempt and by disconnecting, so late callbacks are ignored.
    private var generation = 0

    func connect(host: String, user: String, password: String) {
        self.host = host
        self.user = user
        self.password = password
        wasConnected = false
        attempt = 0
        errorMessage = nil
        phase = .connecting
        open()
    }

    func disconnect() {
        close()
        password = ""
        phase = .idle
    }

    /// Drops the current line and signs in again (used after sleep and from the menu).
    func reconnect() {
        guard phase != .idle else { return }
        attempt = 0
        phase = .reconnecting(attempt: 1)
        open()
    }

    private func close() {
        generation += 1
        let old = connection
        connection = nil
        old?.disconnect()
    }

    private func open() {
        close()
        let current = generation
        let host = self.host
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try AddressPolicy.resolve(host) }
            DispatchQueue.main.async {
                guard let self, self.generation == current else { return }
                switch result {
                case .success(let address): self.start(address)
                case .failure(let error): self.lookUpFailed(error)
                }
            }
        }
    }

    private func start(_ address: String) {
        let settings = VNCConnection.Settings(
            isDebugLoggingEnabled: false,
            hostname: address,
            port: 5900,
            isShared: true,
            isScalingEnabled: true,
            useDisplayLink: false,
            // The app's own KeyboardForwarder sends keys; this mode only permits input.
            inputMode: .forwardKeyboardShortcutsIfNotInUseLocally,
            // The library can only carry Western text and would empty the mini's clipboard
            // whenever Korean text is copied, so sharing stays off.
            isClipboardRedirectionEnabled: false,
            colorDepth: Preferences.fasterPicture ? .depth16Bit : .depth24Bit,
            frameEncodings: VNCFrameEncodingType.defaultFrameEncodings
        )
        let connection = VNCConnection(settings: settings)
        connection.delegate = self
        self.connection = connection
        connection.connect()
    }

    /// After a drop, Tailscale itself may need a moment to return, so keep trying.
    private func lookUpFailed(_ error: Error) {
        guard wasConnected, attempt < ReconnectPolicy.maximumAttempts else {
            return fail(error.localizedDescription)
        }
        retry(after: min(pow(2, Double(attempt)), 15))
    }

    private func ended(with error: Error?) {
        switch ReconnectPolicy.decide(error: error, wasConnected: wasConnected, attempt: attempt) {
        case .retryNow:
            attempt += 1
            open()
        case .retry(let delay):
            retry(after: delay)
        case .stop:
            fail(ReconnectPolicy.message(for: error))
        }
    }

    private func retry(after delay: TimeInterval) {
        close()
        attempt += 1
        phase = .reconnecting(attempt: attempt)
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == current else { return }
            self.open()
        }
    }

    private func fail(_ message: String) {
        disconnect()
        errorMessage = message
    }

    private func onMain(_ connection: VNCConnection, _ work: @escaping (Session) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.connection === connection else { return }
            work(self)
        }
    }
}

extension Session: VNCConnectionDelegate {
    func connection(_ connection: VNCConnection, stateDidChange state: VNCConnection.ConnectionState) {
        let status = state.status
        let error = state.error
        onMain(connection) { session in
            switch status {
            case .connected:
                session.wasConnected = true
                session.attempt = 0
                session.phase = .connected
            case .disconnected:
                session.ended(with: error)
            case .connecting, .disconnecting:
                break
            }
        }
    }

    func connection(_ connection: VNCConnection, credentialFor type: VNCAuthenticationType,
                    completion: @escaping (VNCCredential?) -> Void) {
        DispatchQueue.main.async { [weak self] in
            // Only Apple's account sign-in is used. The old VNC password scheme is refused.
            guard let self, self.connection === connection, type == .appleRemoteDesktop else {
                return completion(nil)
            }
            completion(VNCUsernamePasswordCredential(username: self.user, password: self.password))
        }
    }

    func connection(_ connection: VNCConnection, didCreateFramebuffer framebuffer: VNCFramebuffer) {
        onMain(connection) { $0.onScreen?(connection, framebuffer) }
    }

    func connection(_ connection: VNCConnection, didResizeFramebuffer framebuffer: VNCFramebuffer) {
        onMain(connection) { $0.onScreen?(connection, framebuffer) }
    }

    // The picture and the pointer are handled by the library's own view.
    func connection(_ connection: VNCConnection, didUpdateFramebuffer framebuffer: VNCFramebuffer,
                    x: UInt16, y: UInt16, width: UInt16, height: UInt16) {}
    func connection(_ connection: VNCConnection, didUpdateCursor cursor: VNCCursor) {}
}
