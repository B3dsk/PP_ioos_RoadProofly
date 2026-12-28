import Foundation

/// Opt-in interoperable HTTP adapter. Requires a camera or gateway exposing a
/// compatible JSON recording manifest. It is NOT a proprietary 70mai protocol.
struct CameraRecording: Codable, Identifiable {
    let id: String
    let url: URL
    let startedAt: Date?
    let durationSeconds: Double?
    let name: String?
}

struct CameraManifest: Codable {
    let recordings: [CameraRecording]
}

enum CameraHTTPError: LocalizedError {
    case invalidEndpoint, unsafeAddress, badResponse, noRecordings, oversizedDownload
    var errorDescription: String? {
        switch self {
        case .invalidEndpoint: return "Zadaj platnú URL manifestu kamery."
        case .unsafeAddress: return "Povolené sú len lokálne HTTP/HTTPS adresy."
        case .badResponse: return "Kamera nevrátila platnú odpoveď."
        case .noRecordings: return "Manifest neobsahuje záznamy."
        case .oversizedDownload: return "Stiahnutý súbor prekročil bezpečnostný limit."
        }
    }
}

struct CameraHTTPService {
    private static let localSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.allowsCellularAccess = false
        config.urlCache = nil
        return URLSession(configuration: config, delegate: CameraRedirectPolicy(), delegateQueue: nil)
    }()

    private static func localHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h == "127.0.0.1" || h.hasSuffix(".local") { return true }
        let parts = h.components(separatedBy: ".").compactMap(UInt8.init)
        guard parts.count == 4, parts.map({ String($0) }).joined(separator: ".") == h else { return false }
        return parts[0] == 10 || (parts[0] == 192 && parts[1] == 168) ||
               (parts[0] == 172 && (16...31).contains(parts[1]))
    }

    private static func validate(_ url: URL) throws {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            throw CameraHTTPError.invalidEndpoint
        }
        guard let host = url.host, localHost(host), url.user == nil, url.password == nil else {
            throw CameraHTTPError.unsafeAddress
        }
    }

    static func list(manifestURL: URL) async throws -> [CameraRecording] {
        try validate(manifestURL)
        var request = URLRequest(url: manifestURL)
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await localSession.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 2_000_000 else { throw CameraHTTPError.badResponse }
        if manifestURL.lastPathComponent == "blackvue_vod.cgi" {
            return try blackVueRecordings(data, at: manifestURL)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(CameraManifest.self, from: data)
        guard !manifest.recordings.isEmpty else { throw CameraHTTPError.noRecordings }
        for item in manifest.recordings { try validate(item.url) }
        return manifest.recordings
    }

    static func blackVueRecordings(_ data: Data, at endpoint: URL) throws -> [CameraRecording] {
        try validate(endpoint)
        guard let index = String(data: data, encoding: .utf8) else { throw CameraHTTPError.badResponse }
        var seen = Set<String>()
        var movies = [CameraRecording]()
        for line in index.components(separatedBy: .newlines) {
            guard let field = line.components(separatedBy: ",").first, field.hasPrefix("n:/Record/") else { continue }
            let name = String(field.dropFirst("n:/Record/".count))
            guard !name.contains("/"), !name.contains("\\"), !name.contains("%"), name.lowercased().hasSuffix(".mp4"),
                  seen.insert(name).inserted else { continue }
            let url = endpoint.deletingLastPathComponent().appendingPathComponent("Record").appendingPathComponent(name)
            movies.append(CameraRecording(id: url.absoluteString, url: url, startedAt: nil, durationSeconds: nil, name: name))
        }
        guard !movies.isEmpty else { throw CameraHTTPError.noRecordings }
        return movies
    }

    static func download(_ recording: CameraRecording) async throws -> URL {
        try validate(recording.url)
        let (temporary, response) = try await localSession.download(from: recording.url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw CameraHTTPError.badResponse
        }
        let size = (try FileManager.default.attributesOfItem(atPath: temporary.path)[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0, size <= 4_000_000_000 else { throw CameraHTTPError.oversizedDownload }
        let extensionName = recording.url.pathExtension.lowercased()
        let ext = ["mp4", "mov", "ts"].contains(extensionName) ? extensionName : "mp4"
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "." + ext)
        try FileManager.default.moveItem(at: temporary, to: output)
        return output
    }
}
