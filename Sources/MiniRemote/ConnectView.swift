import ApplicationServices
import MiniRemoteCore
import SwiftUI

struct ConnectView: View {
    @ObservedObject var session: Session
    @State private var host = Preferences.host
    @State private var user = Preferences.user
    @State private var password = ""
    @State private var remember = Preferences.rememberPassword
    @State private var fullScreen = Preferences.fullScreen
    @State private var fasterPicture = Preferences.fasterPicture
    @State private var systemShortcuts = Preferences.systemShortcuts
    @State private var tailscaleOn = AddressPolicy.isTailscaleRunning()

    private enum Field { case host, user, password }
    @FocusState private var focus: Field?

    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
    private var isBusy: Bool { session.phase != .idle }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connect to your Mac mini").font(.title2.weight(.semibold))
                Label(tailscaleOn ? "Tailscale is connected on this Mac" : "Tailscale is off on this Mac",
                      systemImage: tailscaleOn ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(tailscaleOn ? Color.green : Color.orange)
                    .font(.callout)
            }

            Form {
                TextField("Mini", text: $host, prompt: Text("Tailscale name or 100.x address"))
                    .focused($focus, equals: .host)
                TextField("User name", text: $user, prompt: Text("Your account on the mini"))
                    .focused($focus, equals: .user)
                SecureField("Password", text: $password, prompt: Text("That account's password"))
                    .focused($focus, equals: .password)
                Toggle("Remember the password in the Keychain", isOn: $remember)
            }
            .disabled(isBusy)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Open in full screen", isOn: $fullScreen)
                Toggle("Faster picture with fewer colours, for slow Wi-Fi", isOn: $fasterPicture)
                Toggle("Send ⌘Tab, ⌘Space and other system shortcuts to the mini", isOn: $systemShortcuts)
                if systemShortcuts && !AXIsProcessTrusted() {
                    Text("Allow Mini Remote under System Settings → Privacy & Security → Accessibility for this to work.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(isBusy)

            if let message = session.errorMessage {
                Label(message, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if isBusy { ProgressView().controlSize(.small); Text("Connecting…") }
                Spacer()
                if isBusy {
                    Button("Cancel") { session.disconnect() }.keyboardShortcut(.cancelAction)
                } else {
                    Button("Connect", action: connect)
                        .keyboardShortcut(.defaultAction)
                        .disabled(host.isEmpty || user.isEmpty || password.isEmpty)
                }
            }
        }
        .padding(24)
        .frame(width: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if remember, password.isEmpty { password = PasswordStore.load() ?? "" }
            // Start in the first box that still needs filling in.
            DispatchQueue.main.async {
                focus = host.isEmpty ? .host : user.isEmpty ? .user : .password
            }
        }
        .onReceive(timer) { _ in tailscaleOn = AddressPolicy.isTailscaleRunning() }
        .onChange(of: systemShortcuts) { _, isOn in
            guard isOn else { return }
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        }
    }

    private func connect() {
        Preferences.host = AddressPolicy.normalise(host)
        Preferences.user = user.trimmingCharacters(in: .whitespaces)
        Preferences.fullScreen = fullScreen
        Preferences.fasterPicture = fasterPicture
        Preferences.systemShortcuts = systemShortcuts
        Preferences.rememberPassword = remember
        remember ? PasswordStore.save(password) : PasswordStore.delete()
        session.connect(host: Preferences.host, user: Preferences.user, password: password)
    }
}
