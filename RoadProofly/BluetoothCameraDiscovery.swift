import Foundation
import CoreBluetooth

/// iOS cannot enumerate all system-paired Bluetooth accessories.
/// Only BLE devices advertising while scanning, or peripherals previously
/// discovered by this app, can be presented.
@MainActor
final class BluetoothCameraDiscovery: NSObject, ObservableObject, CBCentralManagerDelegate {
    struct Device: Identifiable {
        let id: UUID
        let name: String
        let rssi: Int
    }

    @Published private(set) var devices: [Device] = []
    @Published private(set) var status = "Bluetooth sa inicializuje"
    @Published private(set) var scanning = false
    private var central: CBCentralManager?
    private var known: [UUID: CBPeripheral] = [:]

    func begin() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)
        } else {
            scanIfReady()
        }
    }

    func stop() {
        central?.stopScan()
        scanning = false
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: scanIfReady()
        case .poweredOff: status = "Zapni Bluetooth v iPhone."
        case .unauthorized: status = "Bluetooth nemá povolenie v nastaveniach iOS."
        case .unsupported: status = "Bluetooth LE nie je podporované."
        default: status = "Bluetooth zatiaľ nie je pripravené."
        }
    }

    private func scanIfReady() {
        guard let central, central.state == .poweredOn else { return }
        devices.removeAll()
        status = "Hľadám dostupné Bluetooth LE zariadenia…"
        scanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? peripheral.name ?? "Neznáme BLE zariadenie"
        let signal = RSSI.intValue
        Task { @MainActor in
            self.known[id] = peripheral
            let item = Device(id: id, name: name, rssi: signal)
            if let index = self.devices.firstIndex(where: { $0.id == id }) {
                self.devices[index] = item
            } else {
                self.devices.append(item)
            }
        }
    }
}
