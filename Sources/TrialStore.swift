import Foundation

struct Trial: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var patient: String
    var test: String
    var side: String
    var peak: Double
    var bodyWeight: Double?
    var curve: [[Double]]

    static let g = 9.80665
    var peakN: Double { peak * Trial.g }
    var nPerKg: Double? {
        guard let bw = bodyWeight, bw > 0 else { return nil }
        return peakN / bw
    }
}

struct TestSummary: Identifiable {
    var id: String { test }
    let test: String
    let right: Double?
    let left: Double?
    let bodyWeight: Double?

    var asymmetry: Double? {
        guard let r = right, let l = left, max(r, l) > 0 else { return nil }
        return (1 - min(r, l) / max(r, l)) * 100
    }
    var weakSide: String? {
        guard let r = right, let l = left, r != l else { return nil }
        return r < l ? "D" : "E"
    }
    func nPerKg(_ kg: Double?) -> Double? {
        guard let kg, let bw = bodyWeight, bw > 0 else { return nil }
        return kg * Trial.g / bw
    }
}

struct Deficit: Identifiable {
    var id: String { test }
    let test: String
    let right: Double
    let left: Double
    var percent: Double { (1 - min(right, left) / max(right, left)) * 100 }
    var weakSide: String { right < left ? "D" : "E" }
}

final class TrialStore: ObservableObject {
    @Published var trials: [Trial] = [] {
        didSet { save() }
    }

    private let url = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("trials.json")

    init() {
        if ScaleManager.isDemo {
            let n = UserDefaults.standard.string(forKey: "patient") ?? "Paciente"
            let data: [(String, String, Double)] = [
                ("Abdução quadril", "D", 21.8), ("Abdução quadril", "E", 17.4),
                ("Extensão joelho", "D", 38.2), ("Extensão joelho", "E", 36.9),
                ("RE ombro", "D", 11.3), ("RE ombro", "E", 10.8)
            ]
            trials = data.map { Trial(patient: n, test: $0.0, side: $0.1, peak: $0.2, bodyWeight: 62, curve: []) }
            return
        }
        if let d = try? Data(contentsOf: url),
           let t = try? JSONDecoder().decode([Trial].self, from: d) {
            trials = t
        }
    }

    private func save() {
        if ScaleManager.isDemo { return }
        if let d = try? JSONEncoder().encode(trials) {
            try? d.write(to: url, options: .atomic)
        }
    }

    func trials(for patient: String) -> [Trial] {
        trials.filter { $0.patient == patient }
    }

    /// Melhor pico D vs E por teste, para um paciente.
    func deficits(for patient: String) -> [Deficit] {
        var best: [String: (Double, Double)] = [:]
        for t in trials(for: patient) {
            var v = best[t.test] ?? (0, 0)
            if t.side == "D" { v.0 = max(v.0, t.peak) } else { v.1 = max(v.1, t.peak) }
            best[t.test] = v
        }
        return best
            .filter { $0.value.0 > 0 && $0.value.1 > 0 }
            .map { Deficit(test: $0.key, right: $0.value.0, left: $0.value.1) }
            .sorted { $0.test < $1.test }
    }

    /// Data da sessão mais recente do paciente.
    func lastSessionDate(for patient: String) -> Date? {
        trials(for: patient).map(\.date).max()
    }

    /// Melhor pico por teste e lado, na sessão mais recente (mesmo dia).
    func summaries(for patient: String) -> [TestSummary] {
        guard let day = lastSessionDate(for: patient) else { return [] }
        let cal = Calendar.current
        let list = trials(for: patient).filter { cal.isDate($0.date, inSameDayAs: day) }
        var tests: [String] = []
        for t in list where !tests.contains(t.test) { tests.append(t.test) }
        tests.sort { (testOptions.firstIndex(of: $0) ?? 99) < (testOptions.firstIndex(of: $1) ?? 99) }
        return tests.map { name in
            let r = list.filter { $0.test == name && $0.side == "D" }.map(\.peak).max()
            let l = list.filter { $0.test == name && $0.side == "E" }.map(\.peak).max()
            let bw = list.first { $0.test == name && $0.bodyWeight != nil }?.bodyWeight
            return TestSummary(test: name, right: r, left: l, bodyWeight: bw)
        }
    }

    func csvFile() -> URL {
        let df = ISO8601DateFormatter()
        var s = "paciente,data_hora,teste,lado,pico_kgf,pico_N,N_por_kg,peso_corporal_kg\n"
        for t in trials {
            let nkg = t.nPerKg.map { String(format: "%.3f", $0) } ?? ""
            let bw = t.bodyWeight.map { String(format: "%.1f", $0) } ?? ""
            let name = t.patient.replacingOccurrences(of: ",", with: " ")
            s += "\(name),\(df.string(from: t.date)),\(t.test),\(t.side),"
            s += String(format: "%.2f,%.1f,", t.peak, t.peakN)
            s += "\(nkg),\(bw)\n"
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("dinamometria.csv")
        try? s.write(to: out, atomically: true, encoding: .utf8)
        return out
    }
}
