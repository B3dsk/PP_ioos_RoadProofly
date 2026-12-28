import Foundation
import Darwin

/// Candidate discovery on the iPhone's currently connected Wi-Fi.
/// This is a bounded probe, not a scan of nearby Wi-Fi networks.
enum CameraAddressDiscovery {
    static func candidates() -> [String] {
        var addresses = [String]()
        var head: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&head) == 0, let head {
            defer { freeifaddrs(head) }
            var cursor: UnsafeMutablePointer<ifaddrs>? = head
            while let item = cursor {
                defer { cursor = item.pointee.ifa_next }
                guard String(cString: item.pointee.ifa_name) == "en0",
                      let address = item.pointee.ifa_addr,
                      address.pointee.sa_family == AF_INET else { continue }
                var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                guard getnameinfo(address, socklen_t(address.pointee.sa_len), &buffer,
                                  socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
                let parts = String(cString: buffer).split(separator: ".")
                guard parts.count == 4 else { continue }
                let prefix = parts.prefix(3).joined(separator: ".")
                addresses += [prefix + ".1", prefix + ".254"]
            }
        }
        addresses += ["192.168.0.1", "192.168.1.1", "192.168.42.1", "192.168.100.1"]
        return Array(NSOrderedSet(array: addresses)) as? [String] ?? addresses
    }

    static func findRespondingHost(hosts: [String]? = nil, configuration: URLSessionConfiguration? = nil) async -> String? {
        let config = configuration ?? URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.timeoutIntervalForResource = 2
        config.waitsForConnectivity = false
        config.allowsCellularAccess = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        for host in hosts ?? candidates() {
            guard let url = URL(string: "http://" + host + "/") else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            request.timeoutInterval = 2
            do {
                let (_, response) = try await session.data(for: request)
                if response is HTTPURLResponse { return host }
            } catch {
                // Some embedded servers do not implement HEAD at all.
                request.httpMethod = "GET"
                request.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
                do {
                    let (_, response) = try await session.data(for: request)
                    if response is HTTPURLResponse { return host }
                } catch { continue }
            }
        }
        return nil
    }
}
