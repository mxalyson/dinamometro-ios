import Foundation
import CoreBluetooth

struct Sample: Identifiable {
    let id = UUID()
    let t: Double
    let kg: Double
}

/// Lê a balança WeiHeng WH-C06 (IF_B7W).
/// Ela não usa conexão: transmite o peso no "manufacturer data" do anúncio BLE.
/// No iOS os 2 primeiros bytes são o company ID 0x0100 (little-endian: 00 01),
/// e o peso fica nos bytes 12–13 (big-endian, ÷100 = kg).
final class ScaleManager: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published var status = "Iniciando Bluetooth…"
    @Published var current: Double = 0
    @Published var peak: Double = 0
    @Published var hz: Double = 0
    @Published var samples: [Sample] = []
    @Published var lastHex = ""
    @Published var connected = false

    private(set) var raw: Double = 0
    private var tare: Double = 0
    private var central: CBCentralManager!
    private var stamps: [Double] = []
    private let start = Date()

    var onSample: ((Double, Double) -> Void)?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else {
            status = "Ligue o Bluetooth"
            return
        }
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        status = "Procurando balança… (ligue a balança)"
    }

    func doTare() {
        tare = raw
        peak = 0
    }

    func resetPeak() {
        peak = 0
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn:
            startScan()
        case .unauthorized:
            status = "Permita o Bluetooth em Ajustes > Dinamômetro"
        case .poweredOff:
            status = "Ligue o Bluetooth"
        default:
            status = "Bluetooth indisponível"
        }
    }

    func centralManager(_ c: CBCentralManager,
                        didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any],
                        rssi: NSNumber) {
        guard let d = ad[CBAdvertisementDataManufacturerDataKey] as? Data else { return }
        let b = [UInt8](d)
        guard b.count >= 14, b[0] == 0x00, b[1] == 0x01 else { return }

        lastHex = b.map { String(format: "%02x", $0) }.joined(separator: " ")
        let w = Double((Int(b[12]) << 8) | Int(b[13])) / 100.0
        raw = w
        let kg = max(0, w - tare)
        let t = Date().timeIntervalSince(start)

        stamps.append(t)
        stamps.removeAll { t - $0 > 2 }
        hz = Double(stamps.count) / 2.0

        current = kg
        if kg > peak { peak = kg }
        connected = true
        status = "Conectado: \(p.name ?? "balança")"

        samples.append(Sample(t: t, kg: kg))
        samples.removeAll { t - $0.t > 10 }
        onSample?(t, kg)
    }
}
