import Darwin
import SystemConfiguration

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

public struct NetworkDetails: Equatable, Sendable {
    public var displayName: String
    public var bsdName: String
    public var ipv4: String?

    public init(displayName: String, bsdName: String, ipv4: String?) {
        self.displayName = displayName
        self.bsdName = bsdName
        self.ipv4 = ipv4
    }
}

extension Stats {
    /// Primary interface from the local SystemConfiguration store; no network traffic.
    public static func readNetworkDetails() -> NetworkDetails? {
        guard let store = SCDynamicStoreCreate(nil, "MenuStats" as CFString, nil, nil),
              let global = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
              let bsdName = global["PrimaryInterface"] as? String
        else { return nil }

        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        let displayName = interfaces
            .first { SCNetworkInterfaceGetBSDName($0) as String? == bsdName }
            .flatMap { SCNetworkInterfaceGetLocalizedDisplayName($0) as String? } ?? bsdName
        return NetworkDetails(displayName: displayName, bsdName: bsdName, ipv4: ipv4Address(of: bsdName))
    }

    private static func ipv4Address(of interface: String) -> String? {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0 else { return nil }
        defer { freeifaddrs(addresses) }

        var cursor = addresses
        while let entry = cursor?.pointee {
            defer { cursor = entry.ifa_next }
            guard String(cString: entry.ifa_name) == interface,
                  let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET)
            else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }
}
