#!/usr/bin/env python3
"""Independent check of Apple's screen-sharing sign-in (RFB security type 30).

Used only by CI, to tell a server set-up problem from a fault in the app's library.
Usage: MINI_REMOTE_PASSWORD=… ard-signin.py <host> <user>
"""
import hashlib, os, secrets, socket, struct, subprocess, sys


def read(sock, count):
    data = b""
    while len(data) < count:
        part = sock.recv(count - len(data))
        if not part:
            raise SystemExit("server closed the line")
        data += part
    return data


def main():
    host, user = sys.argv[1], sys.argv[2]
    password = os.environ["MINI_REMOTE_PASSWORD"]
    sock = socket.create_connection((host, 5900), 10)
    sock.settimeout(20)
    print("server version", read(sock, 12))
    sock.sendall(b"RFB 003.008\n")
    types = list(read(sock, read(sock, 1)[0]))
    print("security types", types)
    sock.sendall(bytes([30]))
    generator, size = struct.unpack(">HH", read(sock, 4))
    prime = int.from_bytes(read(sock, size), "big")
    peer = int.from_bytes(read(sock, size), "big")
    print("generator", generator, "key bytes", size)
    private = secrets.randbelow(prime - 2) + 1
    shared = pow(peer, private, prime).to_bytes(size, "big")
    key = hashlib.md5(shared).hexdigest()
    credentials = b"".join((part.encode() + b"\0").ljust(64, b"\0") for part in (user, password))
    cipher = subprocess.run(["openssl", "enc", "-aes-128-ecb", "-nopad", "-K", key],
                            input=credentials, stdout=subprocess.PIPE, check=True).stdout
    sock.sendall(cipher + pow(generator, private, prime).to_bytes(size, "big"))
    result = struct.unpack(">I", read(sock, 4))[0]
    reason = read(sock, struct.unpack(">I", read(sock, 4))[0]).decode() if result else ""
    print("independent sign-in:", "accepted" if result == 0 else f"refused ({reason})")
    raise SystemExit(result != 0)


main()
