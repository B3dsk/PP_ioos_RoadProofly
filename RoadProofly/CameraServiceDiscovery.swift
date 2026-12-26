import Foundation
import Network

struct DiscoveredCameraService: Identifiable, Hashable {
    let name: String
    let type: String
    let domain: String
    var id: String { name + "|" + type + "|" + domain }
}

/// Discovers only services that advertise themselves over Bonjour/mDNS.
/// It cannot enumerate Wi-Fi networks or discover proprietary silent devices.
@MainActor
final class CameraServiceDiscovery: ObservableObject {
    @Published private(set) var services: [DiscoveredCameraService] = []
    @Published private(set) var scanning = false
    @Published private(set) var status = "Vyhľadávanie sieťových služieb nebolo spustené."
    private var browsers: [NWBrowser] = []
    private var servicesByType: [String: [DiscoveredCameraService]] = [:]
    private let queue = DispatchQueue(label: "roadproofly.bonjour")

    func start() {
        stop()
        services = []
        servicesByType = [:]
        scanning = true
        status = "Hľadám služby na aktuálnej lokálnej sieti…"
        for type in ["_rtsp._tcp", "_http._tcp", "_https._tcp", "_onvif._tcp"] {
            let browser = NWBrowser(for: .bonjour(type: type, domain: nil), using: .tcp)
            browser.stateUpdateHandler = { [weak self] state in
                if case .failed(let error) = state {
                    Task { @MainActor [weak self] in
                        self?.status = "Bonjour: " + error.localizedDescription
                    }
                }
            }
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                let found: [DiscoveredCameraService] = results.compactMap { result in
                    guard case let .service(name, type, domain, _) = result.endpoint else { return nil }
                    return DiscoveredCameraService(name: name, type: type, domain: domain)
                }
                Task { @MainActor [weak self] in
                    guard let self, self.scanning else { return }
                    self.servicesByType[type] = found
                    self.services = Array(Set(self.servicesByType.values.flatMap { $0 })).sorted { $0.name < $1.name }
                    self.status = self.services.isEmpty
                        ? "Zatiaľ žiadna inzerovaná služba. Niektoré kamery Bonjour nepodporujú."
                        : "Nájdené sieťové služby: " + String(self.services.count)
                }
            }
            browsers.append(browser)
            browser.start(queue: queue)
        }
    }

    func stop() {
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
        scanning = false
        status = "Vyhľadávanie zastavené."
    }
}
