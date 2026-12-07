import Darwin

public struct NetBytes: Equatable, Sendable {
    public var received: UInt64
    public var sent: UInt64

    public init(received: UInt64, sent: UInt64) {
        self.received = received
        self.sent = sent
    }
}

extension Stats {
    /// Sums physical interfaces (en*) only, so VPN tunnels don't double-count traffic.
    public static func readNetBytes() -> NetBytes {
        var bytes = NetBytes(received: 0, sent: 0)
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0 else { return bytes }
        defer { freeifaddrs(addresses) }

        var cursor = addresses
        while let entry = cursor?.pointee {
            defer { cursor = entry.ifa_next }
            guard entry.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                  String(cString: entry.ifa_name).hasPrefix("en"),
                  let data = entry.ifa_data?.assumingMemoryBound(to: if_data.self).pointee
            else { continue }
            bytes.received += UInt64(data.ifi_ibytes)
            bytes.sent += UInt64(data.ifi_obytes)
        }
        return bytes
    }
}
