# Mini Remote

A Mac app for a MacBook Air that shows a Mac mini's screen in full and controls it, from home or from a café.

- **On the mini:** nothing custom runs. The app connects to the Screen Sharing service that macOS already provides, so it also works at the login window and is not interrupted by macOS's recurring screen-recording prompts.
- **Between the two Macs:** [Tailscale](https://tailscale.com) carries and encrypts everything. No router ports are opened.
- **On the Air:** Mini Remote signs in with the mini's Mac account, shows the screen, and sends the keyboard, mouse and trackpad.

## 1. Prepare the mini (once, at home)

1. Install Tailscale, sign in, and set it to start at login.
2. On Tailscale's Machines page, choose **Disable key expiry** for the mini. Otherwise it signs itself out after 180 days by default.
3. **System Settings → General → Sharing → Screen Sharing:** on. Under **Allow access for**, choose **Only these users** and add only your account.
4. **System Settings → Energy:** turn on **Prevent automatic sleeping when the display is off**, and set the mini to start up after a power failure.
5. Give the account a strong password.

**Restarts:** with FileVault on, the mini stops at its unlock screen after a restart, before Tailscale starts. You then cannot reach it from a café. Turning on automatic login avoids this but requires FileVault to be off, which leaves the disk readable to anyone who takes the mini. If you keep FileVault, avoid restarting the mini while you are away.

## 2. Prepare the Air

1. Install Tailscale and sign in to the same account.
2. Download `Mini-Remote-….zip` from this repository's **Releases** page, open it, and move **Mini Remote** to Applications.
3. Open it. macOS blocks the first launch because the app is not notarised (that needs a paid Apple Developer membership). Go to **System Settings → Privacy & Security**, choose **Open Anyway**, and open it again.
4. Enter the mini's Tailscale name or 100.x address, and your user name and password **on the mini**.

Test it at home first with the Air on a phone hotspot. That is the same situation as a café.

## Keys

Everything you type goes to the mini, except shortcuts that hold **⌃⌥⌘** together:

| Keys | Action |
|---|---|
| ⌃⌥⌘F | Enter or leave full screen |
| ⌃⌥⌘D | Disconnect |
| ⌃⌥⌘R | Reconnect |
| ⌃⌥⌘K | Switch Korean/English on the mini (sends ⌃Space) |
| ⌃⌥⌘S | Spotlight on the mini |
| ⌃⌥⌘T | Switch app on the mini |
| ⌃⌥⌘M | Mission Control on the mini |
| ⌃⌥⌘E | Force Quit on the mini |
| ⌃⌥⌘L | Lock the mini |
| ⌃⌥⌘V | Type the Air's clipboard text on the mini (plain English text only) |

To send ⌘Tab and ⌘Space directly, turn on **Send system shortcuts** and allow Mini Remote under **Privacy & Security → Accessibility**. macOS may ask for this again after each update.

## Security

- The app refuses any address that is not a Tailscale address, and refuses to connect while Tailscale is off. Apple's sign-in does not prove which computer is answering, so on open Wi-Fi a stranger's computer could otherwise collect the password.
- The password is stored only in the macOS Keychain, or not at all.
- A rejected password is never retried automatically.

## Limits

- No sound, file transfer or shared clipboard.
- Suited to ordinary desktop work, not to video, games or live guitar monitoring.

## Development

`swift test` runs the unit tests and `scripts/build-app.sh` builds `dist/Mini Remote.app` (macOS 14 or later, Apple silicon).

GitHub Actions also switches on Screen Sharing on its own Mac and runs `MiniRemoteProbe`, which signs in, checks the picture, moves the pointer, types text and sends shortcuts. To publish a release, raise the number in `VERSION`.

The remote-desktop protocol comes from [RoyalVNCKit](https://github.com/royalapplications/royalvnc) (MIT). See `THIRD-PARTY.md`.
