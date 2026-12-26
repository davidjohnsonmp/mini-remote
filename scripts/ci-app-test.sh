#!/usr/bin/env bash
# CI only: uses the real app the way a person would, on GitHub's desktop, to control the
# desktop session of the account "remotetest". Expects the live test to have run before it.
set -euo pipefail
cd "$(dirname "$0")/.."
SHARED=/Users/Shared/probe
RECEIVED=$SHARED/received.txt
ID=$(id -u remotetest)
FAILED=0
key() { osascript -e "tell application \"System Events\" to $1"; }
picture() { screencapture -x "results/$1.png"; }
check() { if "${@:2}"; then echo "PASS  $1"; else echo "FAIL  $1"; FAILED=1; fi; }
wait_for() { for _ in $(seq 1 "$2"); do grep -qF -- "$1" "$RECEIVED" && return 0; sleep 1; done; cat "$RECEIVED"; return 1; }
connected() { for _ in $(seq 1 30); do netstat -an | grep -q "100.64.0.1.5900 .*ESTABLISHED" && return 0; sleep 1; done; return 1; }

sudo python3 scripts/ci-tunnel.py & sleep 3
sudo launchctl asuser "$ID" sudo -u remotetest env RECEIVE="$RECEIVED" $SHARED/MiniRemoteProbe - - 24 - & sleep 5

BUNDLE=com.davidjohnsonmp.mini-remote
defaults write $BUNDLE host 100.64.0.1
defaults write $BUNDLE user remotetest
defaults write $BUNDLE rememberPassword -bool false
open "dist/Mini Remote.app"; sleep 5
osascript -e 'tell application "System Events" to tell process "MiniRemote" to set frontmost to true'
osascript -e 'tell application "System Events" to tell process "MiniRemote" to set value of attribute "AXFocused" of (first UI element of (entire contents of window 1) whose subrole is "AXSecureTextField") to true' || { key 'keystroke tab'; key 'keystroke tab'; }
sleep 1
key "keystroke \"$MINI_REMOTE_PASSWORD\""; sleep 1
picture app-form
key 'key code 36'
check "the app connects through its Tailscale check" connected
sleep 15; picture app-connected

key 'keystroke "Order, Order 1"'
check "typing in the app reaches the mini" wait_for 'text=Order, Order 1' 20
key 'keystroke "j" using {command down, option down}'
check "shortcuts in the app reach the mini" wait_for '⌥⌘38' 20
osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); $.CGEventPost(0, $.CGEventCreateMouseEvent($(), 5, {x: 500, y: 400}, 0)); delay(1); $.CGEventPost(0, $.CGEventCreateMouseEvent($(), 5, {x: 512, y: 384}, 0)); delay(1)' || true
sleep 2; grep pointer "$RECEIVED" || true

echo "Dropping the line"
sudo pkill -9 screensharingd; sleep 3; picture app-dropped
sleep 25
key 'keystroke " Back"'
check "the app reconnects by itself and still controls the mini" wait_for 'text=Order, Order 1 Back' 20
picture app-reconnected

key 'keystroke "d" using {control down, option down, command down}'; sleep 5
picture app-disconnected
check "⌃⌥⌘D disconnects" bash -c '! netstat -an | grep "100.64.0.1.5900 .*ESTABLISHED"'
check "the app is still running" pgrep -x MiniRemote
exit $FAILED
