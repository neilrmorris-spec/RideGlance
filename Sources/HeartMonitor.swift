import Combine
import CoreBluetooth
import Foundation

/// Reads any strap that uses the standard Bluetooth Heart Rate Service.
/// The first strap found is remembered, so it won't grab another rider's later.
final class HeartMonitor: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var bpm: Int?
    @Published private(set) var note: String? = "Looking for strap"

    private let service = CBUUID(string: "180D")
    private let measurement = CBUUID(string: "2A37")
    private let savedKey = "strapID"

    private var central: CBCentralManager?
    private var strap: CBPeripheral?
    private var staleTimer: Timer?
    private var lastBeat = Date.distantPast
    private var running = false

    func start() {
        guard !running else { return }
        running = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil) // calls connect() when ready
        } else {
            connect()
        }
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.checkStale() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        staleTimer = timer
    }

    func stop() {
        running = false
        staleTimer?.invalidate()
        staleTimer = nil
        dropStrap()
        show(nil, note: "Looking for strap")
    }

    func forgetStrap() {
        UserDefaults.standard.removeObject(forKey: savedKey)
        dropStrap()
        show(nil, note: "Looking for strap")
        connect()
    }

    private func dropStrap() {
        guard let central, central.state == .poweredOn else { strap = nil; return }
        central.stopScan()
        if let old = strap {
            strap = nil
            central.cancelPeripheralConnection(old)
        }
    }

    private func connect() {
        guard running, let central, central.state == .poweredOn, strap == nil else { return }
        if let text = UserDefaults.standard.string(forKey: savedKey), let id = UUID(uuidString: text),
           let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            // No scanning: iOS waits quietly and connects when the strap wakes up.
            attach(known)
        } else if let shared = central.retrieveConnectedPeripherals(withServices: [service]).first {
            attach(shared) // already in use by another app on this phone, such as Strava
        } else {
            central.scanForPeripherals(withServices: [service])
        }
    }

    private func attach(_ peripheral: CBPeripheral) {
        strap = peripheral
        peripheral.delegate = self
        central?.connect(peripheral)
    }

    // MARK: Connection

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            show(nil, note: "Looking for strap")
            connect()
        case .unauthorized:
            strap = nil
            show(nil, note: "Allow Bluetooth in Settings")
        case .poweredOff:
            strap = nil
            show(nil, note: "Turn on Bluetooth")
        default:
            strap = nil
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard running, strap == nil else { return }
        central.stopScan()
        attach(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral === strap else { return }
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: savedKey)
        peripheral.discoverServices([service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        retry(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        retry(peripheral)
    }

    private func retry(_ peripheral: CBPeripheral) {
        guard peripheral === strap else { return }
        strap = nil
        show(nil, note: "Looking for strap")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.connect() }
    }

    // MARK: Heart rate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for found in peripheral.services ?? [] where found.uuid == service {
            peripheral.discoverCharacteristics([measurement], for: found)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for found in service.characteristics ?? [] where found.uuid == measurement {
            peripheral.setNotifyValue(true, for: found)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === strap, let data = characteristic.value,
              let rate = Self.parse([UInt8](data)) else { return }
        lastBeat = Date()
        if rate == 0 {
            show(nil, note: "Check strap contact")
        } else {
            show(rate, note: nil)
        }
    }

    /// Bit 0 of the first byte says whether the rate is one byte or two (low byte first).
    static func parse(_ bytes: [UInt8]) -> Int? {
        guard bytes.count >= 2 else { return nil }
        if bytes[0] & 1 == 0 { return Int(bytes[1]) }
        guard bytes.count >= 3 else { return nil }
        return Int(bytes[1]) | Int(bytes[2]) << 8
    }

    private func checkStale() {
        if bpm != nil, Date().timeIntervalSince(lastBeat) > 6 {
            show(nil, note: "No signal from strap")
        }
    }

    private func show(_ value: Int?, note newNote: String?) {
        if bpm != value { bpm = value }
        if note != newNote { note = newNote }
    }
}
