#!/usr/bin/env python3
"""CI only: opens a VPN-style interface holding a Tailscale-range address.

The app refuses to work without Tailscale. GitHub's Mac has none, so this stands in for it
and lets the real app, with all its checks in place, connect to the same machine.
"""
import fcntl, socket, struct, subprocess, time

CTLIOCGINFO = 0xC0644E03
tunnel = socket.socket(socket.AF_SYSTEM, socket.SOCK_DGRAM, socket.SYSPROTO_CONTROL)
info = fcntl.ioctl(tunnel, CTLIOCGINFO, struct.pack("I96s", 0, b"com.apple.net.utun_control"))
tunnel.connect((struct.unpack("I96s", info)[0], 0))
name = tunnel.getsockopt(socket.SYSPROTO_CONTROL, 2, 32).rstrip(b"\0").decode()
subprocess.run(["ifconfig", name, "100.64.0.2", "100.64.0.3", "up"], check=True)
# The address that stands for the mini.
subprocess.run(["ifconfig", "lo0", "alias", "100.64.0.1", "255.255.255.255"], check=True)
print("tunnel", name, flush=True)
time.sleep(1800)
