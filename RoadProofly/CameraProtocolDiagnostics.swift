import Foundation
import Network

struct CameraProbeResult: Identifiable {
    let id = UUID()
    let endpoint: String
    let result: String
}

/// Read-only diagnostics. Does not send pairing, reset, or camera-control commands.
/// A responding HTTP service is not evidence that the proprietary protocol works.
@MainActor
final class CameraProtocolDiagnostics: ObservableObject {
    @Published private(set) var results: [CameraProbeResult] = []
    @Published private(set) var busy = false
    @Published private(set) var summary = "Diagnostika ešte neprebehla."
    private let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
    private let queue = DispatchQueue(label: "roadproofly.camera.route")
    private var monitoring = false

    func diagnose(host: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        results = []
        let candidate = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let octets = candidate.split(separator: ".").compactMap { UInt8($0) }
        guard octets.count == 4,
              candidate.split(separator: ".").count == 4,
              (octets[0] == 10 || (octets[0] == 192 && octets[1] == 168) ||
               (octets[0] == 172 && (16...31).contains(octets[1]))) else {
            summary = "Zadaj IPv4 adresu kamery z privátnej siete (napr. 192.168.x.x)."
            return
        }
        let base = "http://" + candidate
        guard let url = URL(string: base + "/") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (_, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse {
                if http.statusCode == 405 || http.statusCode == 501 { throw URLError(.unsupportedURL) }
                results.append(CameraProbeResult(endpoint: base, result: "HTTP odpoveď: " + String(http.statusCode)))
                let server = http.value(forHTTPHeaderField: "Server") ?? "neuvedený"
                let type = http.value(forHTTPHeaderField: "Content-Type") ?? "neuvedený"
                results.append(CameraProbeResult(endpoint: "HTTP Server", result: server))
                results.append(CameraProbeResult(endpoint: "Content-Type", result: type))
                summary = "HTTP odpovedá. Hlavičky môžu pomôcť určiť protokol; prístup k videu nie je potvrdený."
            } else {
                summary = "Sieťový server odpovedal, ale nejde o HTTP."
            }
        } catch {
            // Embedded devices sometimes reject HEAD while accepting GET.
            var fallback = URLRequest(url: url)
            fallback.httpMethod = "GET"
            fallback.timeoutInterval = 5
            fallback.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
            do {
                let (_, response) = try await session.data(for: fallback)
                if let http = response as? HTTPURLResponse {
                    results.append(CameraProbeResult(endpoint: base, result: "HTTP GET: " + String(http.statusCode)))
                    summary = "HTTP odpovedá na GET. Video a kompatibilita kamery ešte nie sú potvrdené."
                } else {
                    summary = "Server nevrátil platnú HTTP odpoveď."
                }
            } catch {
                results.append(CameraProbeResult(endpoint: base, result: error.localizedDescription))
                summary = "HTTP HEAD ani GET neuspeli. Skontroluj Wi-Fi, IP adresu a protokol kamery."
            }
        }
    }
}
