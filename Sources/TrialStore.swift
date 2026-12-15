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
    /// nil ou "max" = força máxima (CIVM); "endurance" = resistência (repetições)
    var kind: String? = nil

    var isEndurance: Bool { kind == "endurance" }

    static let g = 9.80665
    var peakN: Double { peak * Trial.g }
    var nPerKg: Double? {
        guard let bw = bodyWeight, bw > 0 else { return nil }
        return peakN / bw
    }
}

/// Dados clínicos opcionais do paciente (aparecem no relatório).
struct PatientInfo: Codable {
    var age = ""
    var sex = ""
    var dominance = ""
    var diagnosis = ""
    var notes = ""
}

struct TestSummary: Identifiable {
    var id: String { test }
    let test: String
    let rightTrials: [Trial]
    let leftTrials: [Trial]
    let bodyWeight: Double?

    var right: Double? { rightTrials.map(\.peak).max() }
    var left: Double? { leftTrials.map(\.peak).max() }
    var bestRight: Trial? { rightTrials.max { $0.peak < $1.peak } }
    var bestLeft: Trial? { leftTrials.max { $0.peak < $1.peak } }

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
    func mean(_ side: String) -> Double? {
        let v = (side == "D" ? rightTrials : leftTrials).map(\.peak)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
    /// Coeficiente de variação entre tentativas (%), quando há 2+.
    func cv(_ side: String) -> Double? {
        let v = (side == "D" ? rightTrials : leftTrials).map(\.peak)
        guard v.count >= 2, let m = mean(side), m > 0 else { return nil }
        let sd = sqrt(v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count - 1))
        return sd / m * 100
    }
}

struct RatioRow: Identifiable {
    var id: String { name }
    let name: String
    let right: Double?
    let left: Double?
}

struct EvolutionRow: Identifiable {
    var id: String { test }
    let test: String
    let prevRight: Double?, curRight: Double?
    let prevLeft: Double?, curLeft: Double?
    func delta(_ prev: Double?, _ cur: Double?) -> Double? {
        guard let p = prev, let c = cur, p > 0 else { return nil }
        return (c - p) / p * 100
    }
}

final class TrialStore: ObservableObject {
    @Published var trials: [Trial] = [] {
        didSet { save() }
    }
    @Published var patients: [String: PatientInfo] = [:] {
        didSet { savePatients() }
    }

    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var url: URL { docs.appendingPathComponent("trials.json") }
    private var pURL: URL { docs.appendingPathComponent("patients.json") }

    init() {
        if ScaleManager.isDemo {
            loadDemo()
            return
        }
        if let d = try? Data(contentsOf: url),
           let t = try? JSONDecoder().decode([Trial].self, from: d) {
            trials = t
        }
        if let d = try? Data(contentsOf: pURL),
           let p = try? JSONDecoder().decode([String: PatientInfo].self, from: d) {
            patients = p
        }
    }

    private func save() {
        if ScaleManager.isDemo { return }
        if let d = try? JSONEncoder().encode(trials) {
            try? d.write(to: url, options: .atomic)
        }
    }

    private func savePatients() {
        if ScaleManager.isDemo { return }
        if let d = try? JSONEncoder().encode(patients) {
            try? d.write(to: pURL, options: .atomic)
        }
    }

    func info(_ patient: String) -> PatientInfo { patients[patient] ?? PatientInfo() }
    func setInfo(_ patient: String, _ i: PatientInfo) { patients[patient] = i }

    func trials(for patient: String) -> [Trial] {
        trials.filter { $0.patient == patient }
    }

    /// Dias de sessão do paciente, do mais recente para o mais antigo.
    func sessionDays(for patient: String) -> [Date] {
        let cal = Calendar.current
        var days: [Date] = []
        for t in trials(for: patient).sorted(by: { $0.date > $1.date }) {
            if !days.contains(where: { cal.isDate($0, inSameDayAs: t.date) }) { days.append(t.date) }
        }
        return days
    }

    func lastSessionDate(for patient: String) -> Date? { sessionDays(for: patient).first }

    func summaries(for patient: String, on day: Date? = nil) -> [TestSummary] {
        guard let day = day ?? lastSessionDate(for: patient) else { return [] }
        let cal = Calendar.current
        let list = trials(for: patient).filter { cal.isDate($0.date, inSameDayAs: day) && !$0.isEndurance }
            .sorted { $0.date < $1.date }
        var tests: [String] = []
        for t in list where !tests.contains(t.test) { tests.append(t.test) }
        tests.sort { (testOptions.firstIndex(of: $0) ?? 99) < (testOptions.firstIndex(of: $1) ?? 99) }
        return tests.map { name in
            TestSummary(test: name,
                        rightTrials: list.filter { $0.test == name && $0.side == "D" },
                        leftTrials: list.filter { $0.test == name && $0.side == "E" },
                        bodyWeight: list.last { $0.bodyWeight != nil }?.bodyWeight)
        }
    }

    /// Testes de resistência da sessão (mais recente, se day == nil).
    func endurance(for patient: String, on day: Date? = nil) -> [Trial] {
        guard let day = day ?? lastSessionDate(for: patient) else { return [] }
        let cal = Calendar.current
        return trials(for: patient)
            .filter { $0.isEndurance && cal.isDate($0.date, inSameDayAs: day) }
            .sorted { $0.date < $1.date }
    }

    /// Referências das razões (Ajustes). nil = sem referência.
    static func ratioReference(_ name: String) -> Double? {
        let key = "ref_" + name
        if let s = UserDefaults.standard.string(forKey: key) {
            return Double(s.replacingOccurrences(of: ",", with: "."))
        }
        return defaultRefs[name]
    }
    static let defaultRefs: [String: Double] = [
        "Isquiotibiais/Quadríceps (I/Q)": 0.60,
        "RE/RI de ombro": 0.70
    ]

    /// Resumo da sessão anterior à mais recente (para evolução).
    func previousSummaries(for patient: String) -> (Date, [TestSummary])? {
        let days = sessionDays(for: patient)
        guard days.count >= 2 else { return nil }
        return (days[1], summaries(for: patient, on: days[1]))
    }

    static let ratioPairs: [(String, String, String)] = [
        ("Isquiotibiais/Quadríceps (I/Q)", "Flexão joelho", "Extensão joelho"),
        ("RE/RI de ombro", "RE ombro", "RI ombro"),
        ("Abdutores/Adutores de quadril", "Abdução quadril", "Adução quadril"),
        ("RE/RI de quadril", "RE quadril", "RI quadril"),
        ("Extensores/Flexores de quadril", "Extensão quadril", "Flexão quadril")
    ]

    static func ratios(_ list: [TestSummary]) -> [RatioRow] {
        ratioPairs.compactMap { name, num, den in
            guard let n = list.first(where: { $0.test == num }),
                  let d = list.first(where: { $0.test == den }) else { return nil }
            func r(_ a: Double?, _ b: Double?) -> Double? {
                guard let a, let b, b > 0 else { return nil }
                return a / b
            }
            let row = RatioRow(name: name, right: r(n.right, d.right), left: r(n.left, d.left))
            return (row.right == nil && row.left == nil) ? nil : row
        }
    }

    static func evolution(current: [TestSummary], previous: [TestSummary]) -> [EvolutionRow] {
        current.compactMap { c in
            guard let p = previous.first(where: { $0.test == c.test }) else { return nil }
            return EvolutionRow(test: c.test, prevRight: p.right, curRight: c.right,
                                prevLeft: p.left, curLeft: c.left)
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

    // MARK: - Demonstração (simulador / capturas de tela)

    private func loadDemo() {
        let n = UserDefaults.standard.string(forKey: "patient") ?? "Paciente"
        func curve(_ peak: Double) -> [[Double]] {
            stride(from: 0.0, through: 5.0, by: 1.0 / 7.0).map { t in
                let rise = min(1, t / 1.1)
                let fall = t > 4.2 ? max(0, 1 - (t - 4.2) / 0.6) : 1
                return [t, peak * sin(rise * .pi / 2) * fall * (0.97 + 0.03 * sin(t * 7))]
            }
        }
        let now = Date()
        let before = Calendar.current.date(byAdding: .day, value: -21, to: now) ?? now
        let today: [(String, String, [Double])] = [
            ("Abdução quadril", "D", [21.1, 21.8, 21.5]), ("Abdução quadril", "E", [16.9, 17.4, 17.0]),
            ("Adução quadril", "D", [19.6, 20.3]), ("Adução quadril", "E", [18.8, 19.5]),
            ("Extensão joelho", "D", [37.5, 38.2, 37.9]), ("Extensão joelho", "E", [36.1, 36.9, 36.4]),
            ("Flexão joelho", "D", [21.0, 21.6]), ("Flexão joelho", "E", [18.2, 18.9]),
            ("RE ombro", "D", [11.0, 11.3]), ("RE ombro", "E", [10.5, 10.8]),
            ("RI ombro", "D", [15.2, 15.6]), ("RI ombro", "E", [15.0, 15.3]),
            ("Flexão plantar", "D", [42.0, 43.1]), ("Flexão plantar", "E", [38.5, 39.0])
        ]
        let past: [(String, String, Double)] = [
            ("Abdução quadril", "D", 20.4), ("Abdução quadril", "E", 14.9),
            ("Extensão joelho", "D", 36.0), ("Extensão joelho", "E", 32.2),
            ("Flexão joelho", "D", 20.1), ("Flexão joelho", "E", 16.0)
        ]
        var out: [Trial] = []
        for (test, side, peak) in past {
            out.append(Trial(date: before, patient: n, test: test, side: side, peak: peak,
                             bodyWeight: 62, curve: curve(peak)))
        }
        for (test, side, peaks) in today {
            for p in peaks {
                out.append(Trial(date: now, patient: n, test: test, side: side, peak: p,
                                 bodyWeight: 62, curve: curve(p)))
            }
        }
        func enduranceCurve(_ peaks: [Double]) -> [[Double]] {
            var c: [[Double]] = []
            var t = 0.0
            for p in peaks {
                for k in 0..<35 {   // 5 s de contração
                    let tt = Double(k) / 7.0
                    let rise = min(1, tt / 0.9)
                    let fall = tt > 4.3 ? max(0, 1 - (tt - 4.3) / 0.6) : 1
                    c.append([t + tt, p * sin(rise * .pi / 2) * fall * (1 - 0.06 * tt / 5)])
                }
                t += 5
                for k in 0..<28 { c.append([t + Double(k) / 7.0, 0.2]) }   // 4 s de descanso
                t += 4
            }
            return c
        }
        out.append(Trial(date: now, patient: n, test: "Flexão joelho", side: "D", peak: 21.4,
                         bodyWeight: 62, curve: enduranceCurve([21.4, 20.1, 19.0]), kind: "endurance"))
        out.append(Trial(date: now, patient: n, test: "Flexão joelho", side: "E", peak: 18.6,
                         bodyWeight: 62, curve: enduranceCurve([18.6, 16.9, 15.2]), kind: "endurance"))
        trials = out
        patients = [n: PatientInfo(age: "34", sex: "Feminino", dominance: "Direito",
                                   diagnosis: "Dor patelofemoral à esquerda",
                                   notes: "Reavaliação após 3 semanas de fortalecimento. Manter foco em abdutores e extensores do quadril à esquerda.")]
    }
}
