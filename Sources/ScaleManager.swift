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

    static let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
    private var demoTimer: Timer?

    override init() {
        super.init()
        if ScaleManager.isDemo {
            startDemo()
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    /// Modo demonstração (simulador/capturas de tela): gera uma curva de força falsa a ~7 Hz.
    private func startDemo() {
        status = "Conectado: IF_B7W (demonstração)"
        connected = true
        demoTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 7.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let t = Date().timeIntervalSince(self.start)
            let phase = t.truncatingRemainder(dividingBy: 6)
            let kg = phase < 4 ? 22 * sin(min(phase, 1.2) / 1.2 * .pi / 2) + Double.random(in: -0.4...0.4) : 0.3
            self.ingest(kg: max(0, kg), t: t, name: "IF_B7W")
        }
    }

    private func ingest(kg w: Double, t: Double, name: String) {
        raw = w
        let kg = max(0, w - tare)
        stamps.append(t)
        stamps.removeAll { t - $0 > 2 }
        hz = Double(stamps.count) / 2.0
        current = kg
        if kg > peak { peak = kg }
        samples.append(Sample(t: t, kg: kg))
        samples.removeAll { t - $0.t > 10 }
        onSample?(t, kg)
    }

    func startScan() {
        if ScaleManager.isDemo { return }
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
        connected = true
        status = "Conectado: \(p.name ?? "balança")"
        ingest(kg: w, t: Date().timeIntervalSince(start), name: p.name ?? "balança")
    }
}
