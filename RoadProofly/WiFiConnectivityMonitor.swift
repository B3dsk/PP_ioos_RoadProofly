import Foundation
import Network

/// Network path detection does not require the Wi-Fi information entitlement.
/// A Wi-Fi path is NOT proof that the selected dashcam is reachable.
@MainActor
final class WiFiConnectivityMonitor: ObservableObject {
    @Published private(set) var status = "Kontrola Wi-Fi sa ešte nespustila."
    @Published private(set) var wifiAvailable = false
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "sk.b3d.roadproofly.wifi-monitor")

    func start() {
        guard monitor == nil else { return }
        let observer = NWPathMonitor(requiredInterfaceType: .wifi)
        monitor = observer
        observer.pathUpdateHandler = { [weak self] path in
            let wifi = path.status == .satisfied
            let message: String
            if wifi {
                message = "iPhone používa Wi-Fi. Názov siete a komunikácia s kamerou zatiaľ nie sú potvrdené."
            } else {
                message = "Wi-Fi rozhranie nie je dostupné. Skontroluj spojenie s kamerou v Nastaveniach iPhonu."
            }
            Task { @MainActor [weak self] in
                self?.wifiAvailable = wifi
                self?.status = message
            }
        }
        observer.start(queue: queue)
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
    }

    deinit { monitor?.cancel() }
}
