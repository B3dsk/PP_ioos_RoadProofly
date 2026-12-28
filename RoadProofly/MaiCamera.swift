import Foundation
import CryptoKit
import Darwin

/// Wire format documented in trunone/70mai_dashcam, protocol/core.
final class CameraRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct MaiMovie: Identifiable {
    let url: URL
    let size: Int64
    var id: URL { url }
}

struct MaiCamera {
    struct Failure: LocalizedError {
        let message: String
        let cameraCode: Int?
        var errorDescription: String? { message }
        init(_ message: String, cameraCode: Int? = nil) {
            self.message = message
            self.cameraCode = cameraCode
        }
    }

    private let base: URL
    private let session: URLSession
    private let clientIP: String
    init(host: String, clientIP: String, port: UInt16 = 80, configuration: URLSessionConfiguration = .ephemeral) throws {
        let octets = host.components(separatedBy: ".").compactMap(UInt8.init)
        guard octets.count == 4, octets.map({ String($0) }).joined(separator: ".") == host,
              host == "127.0.0.1" || octets[0] == 10 || (octets[0] == 192 && octets[1] == 168) ||
                (octets[0] == 172 && (16...31).contains(octets[1])),
              let base = URL(string: "http://" + host + (port == 80 ? "" : ":\(port)")) else { throw Failure("Zadaj lokálnu IPv4 adresu kamery.") }
        self.base = base
        self.clientIP = clientIP
        configuration.allowsCellularAccess = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 18
        session = URLSession(configuration: configuration, delegate: CameraRedirectPolicy(), delegateQueue: nil)
    }

    func close() { session.invalidateAndCancel() }

    static func wifiIP() throws -> String {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { throw Failure("Wi-Fi nie je dostupná.") }
        defer { freeifaddrs(head) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = head
        while let current = pointer {
            let item = current.pointee
            pointer = item.ifa_next
            guard String(cString: item.ifa_name) == "en0", let address = item.ifa_addr,
                  address.pointee.sa_family == AF_INET else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: buffer)
            }
        }
        throw Failure("Najprv pripoj iPhone k Wi-Fi kamery.")
    }

    private var timestamp: String { String(Int(Date().timeIntervalSince1970)) }

    private func request(_ endpoint: String, parameters: String, signatureInput: String) async throws -> [String: Any] {
        let signature = Insecure.MD5.hash(data: Data(signatureInput.utf8)).map { String(format: "%02x", $0) }.joined()
        var parts = URLComponents(url: base.appendingPathComponent("cgi-bin").appendingPathComponent(endpoint), resolvingAgainstBaseURL: false)!
        parts.percentEncodedQuery = parameters + "&-signkey=" + signature
        var signedRequest = URLRequest(url: parts.url!)
        signedRequest.timeoutInterval = 18
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: signedRequest)
        } catch {
            let detail = error as NSError
            throw Failure("Spojenie s \(base.host ?? "kamerou") zlyhalo pri \(endpoint). \(detail.localizedDescription) (\(detail.domain), kód \(detail.code)). Skontroluj povolenie Lokálna sieť a IP adresu kamery.")
        }
        guard let http = response as? HTTPURLResponse else { throw Failure("Zariadenie nevrátilo HTTP odpoveď pri \(endpoint).") }
        guard http.statusCode == 200 else { throw Failure("Zariadenie odmietlo \(endpoint): HTTP \(http.statusCode). Podpora tohto rozhrania pre kameru nie je potvrdená.") }
        guard data.count <= 2_000_000 else { throw Failure("Odpoveď kamery pri \(endpoint) je príliš veľká.") }
        if String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "success" {
            return ["ResultCode": 0]
        }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let code = object["ResultCode"] ?? object["status"] ?? object["Result"] else {
            throw Failure("Zariadenie vrátilo pri \(endpoint) neznámu odpoveď. Podpora tohto modelu nie je potvrdená.")
        }
        guard String(describing: code) == "0" else {
            let numericCode = (code as? NSNumber)?.stringValue ?? Int(String(describing: code)).map { String($0) }
            throw Failure("Kamera odmietla \(endpoint)" + (numericCode.map { " (kód \($0))" } ?? "") + ".", cameraCode: numericCode.flatMap(Int.init))
        }
        return object
    }

    private func signed(_ name: String, _ parameters: String, _ token: String) async throws -> [String: Any] {
        try await request(name, parameters: parameters, signatureInput: name + "?" + parameters + token)
    }

    func pair() async throws -> String {
        let user = String(Int.random(in: 100000...999999))
        let salt = "73VpsAfdety8FDd0"
        let bind = try await request("BindByBanya.cgi", parameters: "&-usr=" + user, signatureInput: user + salt)
        let fields = bind["Result"] as? [String: Any] ?? bind
        guard let token = fields["Token"] as? String, !token.isEmpty, let rawTime = fields["timestamp"],
              let time = UInt64(String(describing: rawTime)) else { throw Failure("Kamera nevrátila údaje pre párovanie.") }
        let stamp = String(time)
        // Some devices return a pending status until the user presses the camera's button.
        // Never register the client unless the camera confirms the pairing request.
        let deadline = Date().addingTimeInterval(30)
        var confirmation: [String: Any]?
        while confirmation == nil {
            do {
                confirmation = try await request("UserconfirmByBanya.cgi", parameters: "&-timestamp=" + stamp, signatureInput: stamp + salt)
            } catch let failure as Failure where failure.cameraCode == -6674 {
                guard Date() < deadline else { throw Failure("Kamera nepotvrdila párovanie v časovom limite. Skús to znova a potvrď prístup na kamere.") }
                try await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        guard let confirm = confirmation else { throw Failure("Kamera nepotvrdila párovanie.") }
        let confirmed = confirm["Result"] as? [String: Any] ?? confirm
        let active = confirmed["Token"] as? String ?? token
        try await register(token: active)
        return active
    }

    func register(token: String) async throws {
        _ = try await signed("client.cgi", "&-operation=register&-ip=" + clientIP + "&-timestamp=" + timestamp, token)
    }

    private func album(_ open: Bool, _ token: String) async throws {
        _ = try await signed("setaccessalbum.cgi", "&-enable=" + (open ? "0" : "1") + "&-timestamp=" + timestamp, token)
    }

    private func withAlbum<T>(_ token: String, operation: () async throws -> T) async throws -> T {
        // Only attempt to restore recording mode after album access was granted.
        try await album(true, token)
        let result: T
        do {
            result = try await operation()
        } catch {
            let original = error
            do {
                try await album(false, token)
            } catch {
                throw Failure("Album sa nepodarilo zatvoriť. Skontroluj na kamere, či znovu nahráva. Pôvodná chyba: " + original.localizedDescription)
            }
            throw original
        }
        do {
            try await album(false, token)
        } catch {
            throw Failure("Album sa nepodarilo zatvoriť. Skontroluj na kamere, či znovu nahráva: " + error.localizedDescription)
        }
        return result
    }

    func list(token: String) async throws -> [MaiMovie] {
        try await withAlbum(token) {
            let response = try await signed("getfilecount.cgi", "-timestamp=" + timestamp, token)
            guard let categories = response["Result"] as? [[String: Any]] else { throw Failure("Neplatný zoznam kategórií.") }
            var movies = [MaiMovie]()
            var seen = Set<URL>()
            for category in categories {
                guard let type = Int(String(describing: category["type"] ?? "")), (0...2).contains(type),
                      let count = Int(String(describing: category["count"] ?? "")), count > 0 else { continue }
                guard count <= 100_000 else { throw Failure("Neplatný počet záznamov.") }
                for start in stride(from: 1, through: count, by: 100) {
                    let params = "&-start=\(start)&-end=\(min(start + 99, count))&-type=\(type)&-timestamp=\(timestamp)"
                    let page = try await signed("getfilelist.cgi", params, token)
                    guard let rows = page["Result"] as? [[String: Any]] else { throw Failure("Neplatná stránka albumu.") }
                    for row in rows {
                        guard let dir = row["path"] as? String, let name = row["name"] as? String,
                              !name.contains("/"), !name.contains("\\"), !name.contains("%"),
                              let size = Int64(String(describing: row["size"] ?? "")) else { continue }
                        let pieces = dir.split(separator: "/").map(String.init)
                        guard pieces.first?.lowercased() == "sd", !pieces.contains(where: { $0 == "." || $0 == ".." || $0.contains("%") || $0.contains("\\") }) else { continue }
                        let url = (pieces + [name]).reduce(base) { $0.appendingPathComponent($1) }
                        let bytes = size < 0 ? size + 4_294_967_296 : size
                        if ["mp4","mov","ts"].contains(url.pathExtension.lowercased()), bytes > 0, seen.insert(url).inserted {
                            movies.append(MaiMovie(url: url, size: bytes))
                        }
                    }
                }
            }
            return movies
        }
    }

    func download(_ movie: MaiMovie, token: String) async throws -> URL {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(movie.url.pathExtension)
        do {
            return try await withAlbum(token) {
                let (file, response) = try await session.download(from: movie.url)
                let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard (response as? HTTPURLResponse)?.statusCode == 200, size.map(Int64.init) == movie.size else {
                    throw Failure("Prenos je neúplný. Skús video stiahnuť znova.")
                }
                try FileManager.default.moveItem(at: file, to: destination)
                return destination
            }
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}
