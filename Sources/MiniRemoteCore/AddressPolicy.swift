import Foundation

/// Decides which addresses the app may send your Mac password to.
///
/// Apple's screen-sharing sign-in does not prove the identity of the server, and the
/// picture is not encrypted. On a café network a stranger's machine could own the same
/// private address as the mini at home. The app therefore only talks to Tailscale
/// addresses, where WireGuard authenticates the other machine and encrypts everything.
public enum AddressPolicy {
    public static func isTailscale(_ address: String) -> Bool {
        var v4 = in_addr()
        if inet_pton(AF_INET, address, &v4) == 1 {
            // 100.64.0.0/10
            return UInt32(bigEndian: v4.s_addr) & 0xFFC0_0000 == 0x6440_0000
        }
        var v6 = in6_addr()
        if inet_pton(AF_INET6, address, &v6) == 1 {
            // fd7a:115c:a1e0::/48
            return withUnsafeBytes(of: &v6) { Array($0.prefix(6)) } == [0xfd, 0x7a, 0x11, 0x5c, 0xa1, 0xe0]
        }
        return false
    }

    /// True when this Mac itself currently holds a Tailscale address on a VPN tunnel.
    /// Without this check, a 100.x address would be sent out over the café network
    /// whenever Tailscale is switched off.
    public static func isTailscaleRunning() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return false }
        defer { freeifaddrs(list) }
        var cursor = list
        while let item = cursor?.pointee {
            cursor = item.ifa_next
            guard let addr = item.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  item.ifa_flags & UInt32(IFF_UP) != 0,
                  String(cString: item.ifa_name).hasPrefix("utun"),
                  let text = numericHost(addr, length: socklen_t(MemoryLayout<sockaddr_in>.size))
            else { continue }
            if isTailscale(text) { return true }
        }
        return false
    }

    public enum Failure: LocalizedError, Equatable {
        case empty
        case tailscaleOff
        case notFound(String)
        case notTailscale(String)

        public var errorDescription: String? {
            switch self {
            case .empty:
                return "Enter the Mac mini's Tailscale name or address."
            case .tailscaleOff:
                return "Tailscale is not connected on this Mac. Open Tailscale, sign in, then try again."
            case .notFound(let host):
                return "No computer called “\(host)” was found. Check the name in Tailscale and that the mini is online."
            case .notTailscale(let host):
                return "“\(host)” is not a Tailscale address, so your password was not sent. Use the mini's name or 100.x address shown in Tailscale."
            }
        }
    }

    /// Resolves a name to a numeric Tailscale address, or explains why it may not be used.
    /// Blocking: call it off the main thread.
    public static func resolve(_ input: String) throws -> String {
        let host = normalise(input)
        guard !host.isEmpty else { throw Failure.empty }
        guard isTailscaleRunning() else { throw Failure.tailscaleOff }
        let addresses = lookUp(host)
        guard !addresses.isEmpty else { throw Failure.notFound(host) }
        guard let match = addresses.first(where: isTailscale) else { throw Failure.notTailscale(host) }
        return match
    }

    /// Accepts what people paste: spaces, "vnc://", a trailing slash.
    public static func normalise(_ input: String) -> String {
        var host = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = host.range(of: "://") { host = String(host[range.upperBound...]) }
        if let at = host.lastIndex(of: "@") { host = String(host[host.index(after: at)...]) }
        while host.hasSuffix("/") { host.removeLast() }
        return host
    }

    private static func lookUp(_ host: String) -> [String] {
        var hints = addrinfo()
        hints.ai_socktype = SOCK_STREAM
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &result) == 0 else { return [] }
        defer { freeaddrinfo(result) }
        var found: [String] = []
        var cursor = result
        while let item = cursor?.pointee {
            if let addr = item.ai_addr, let text = numericHost(addr, length: item.ai_addrlen) {
                found.append(text)
            }
            cursor = item.ai_next
        }
        return found
    }

    private static func numericHost(_ addr: UnsafePointer<sockaddr>, length: socklen_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(addr, length, &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return String(cString: buffer)
    }
}
