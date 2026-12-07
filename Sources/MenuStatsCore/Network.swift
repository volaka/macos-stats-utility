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
    /// Physical interfaces (en*) only, so VPN tunnels don't double-count traffic. Reads the 64-bit
    /// counters: the ones `getifaddrs` returns wrap every 4 GB.
    public static func readNetBytes() -> [String: NetBytes] {
        var query: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&query, u_int(query.count), nil, &length, nil, 0) == 0 else { return [:] }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&query, u_int(query.count), &buffer, &length, nil, 0) == 0 else { return [:] }

        var interfaces: [String: NetBytes] = [:]
        buffer.withUnsafeBytes { raw in
            var offset = 0
            // Every message starts with its length (2 bytes), a version and its type.
            while offset + 4 <= length {
                let size = Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard size > 0, offset + size <= length else { return }
                defer { offset += size }
                guard Int32(raw[offset + 3]) == RTM_IFINFO2, size >= MemoryLayout<if_msghdr2>.size else { continue }
                let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                guard if_indextoname(UInt32(message.ifm_index), &name) != nil else { continue }
                let bsdName = name.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
                guard bsdName.hasPrefix("en") else { continue }
                interfaces[bsdName] = NetBytes(
                    received: message.ifm_data.ifi_ibytes, sent: message.ifm_data.ifi_obytes)
            }
        }
        return interfaces
    }

    /// Bytes moved between two readings, interface by interface. An interface that is new, gone or
    /// reset (its counter went backwards) adds nothing, so none of those can look like traffic.
    public static func netDelta(from old: [String: NetBytes], to new: [String: NetBytes]) -> NetBytes {
        var delta = NetBytes(received: 0, sent: 0)
        for (name, current) in new {
            guard let previous = old[name] else { continue }
            if current.received >= previous.received { delta.received += current.received - previous.received }
            if current.sent >= previous.sent { delta.sent += current.sent - previous.sent }
        }
        return delta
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
