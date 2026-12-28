import Foundation
import CoreBluetooth

/// iOS cannot enumerate all system-paired Bluetooth accessories.
/// Only BLE devices advertising while scanning, or peripherals previously
/// discovered by this app, can be presented.
@MainActor
final class BluetoothCameraDiscovery: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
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

    @Published private(set) var selected: UUID?
    @Published private(set) var connected: UUID?
    private var pendingReconnect: UUID?
    private var timeout: Task<Void, Never>?

    func connect(_ id: UUID) {
        if central == nil || central?.state == .unknown || central?.state == .resetting {
            pendingReconnect = id
            if central == nil { begin() }
            status = "Čakám na Bluetooth…"
            return
        }
        guard selected == nil, let central, central.state == .poweredOn,
              let peripheral = known[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else {
            status = "Spusti vyhľadávanie a skús pripojenie znova."
            return
        }
        stop()
        known[id] = peripheral
        selected = id
        status = "Pripájam Bluetooth zariadenie…"
        central.connect(peripheral)
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, self?.selected == id, self?.connected == nil else { return }
            self?.disconnect()
            self?.status = "Zariadenie neodpovedalo."
        }
    }

    func disconnect() {
        pendingReconnect = nil
        timeout?.cancel()
        if let selected, let device = known[selected] { central?.cancelPeripheralConnection(device) }
        selected = nil
        connected = nil
        status = "Bluetooth zariadenie odpojené."
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard selected == peripheral.identifier else { central.cancelPeripheralConnection(peripheral); return }
        timeout?.cancel()
        connected = peripheral.identifier
        status = "Bluetooth pripojené. Načítavam služby…"
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard connected == peripheral.identifier else { return }
        status = error?.localizedDescription ?? "Bluetooth pripojené. Počet dostupných služieb: " + String(peripheral.services?.count ?? 0)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard selected == peripheral.identifier else { return }
        selected = nil
        connected = nil
        timeout?.cancel()
        status = error?.localizedDescription ?? "Zariadenie ukončilo Bluetooth spojenie."
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard selected == peripheral.identifier else { return }
        selected = nil
        connected = nil
        timeout?.cancel()
        status = error?.localizedDescription ?? "Bluetooth spojenie sa nepodarilo."
    }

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
        if central.state != .poweredOn { selected = nil; connected = nil; scanning = false; timeout?.cancel() }
        switch central.state {
        case .poweredOn:
            if let id = pendingReconnect {
                pendingReconnect = nil
                connect(id)
            } else { scanIfReady() }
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
