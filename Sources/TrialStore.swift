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
    /// Dor durante a tentativa na Escala Visual Analógica (0–10).
    var pain: Int? = nil
    /// Braço de alavanca (distância eixo articular → ponto de aplicação da força), em cm.
    var leverArmCm: Double? = nil
    /// Padronização da posição / ângulo articular / fixação.
    var position: String? = nil

    var isEndurance: Bool { kind == "endurance" }

    static let g = 9.80665
    var peakN: Double { peak * Trial.g }
    var nPerKg: Double? {
        guard let bw = bodyWeight, bw > 0 else { return nil }
        return peakN / bw
    }
    var torqueNm: Double? {
        guard let cm = leverArmCm, cm > 0 else { return nil }
        return peakN * (cm / 100.0)
    }
    var torquePerKg: Double? {
        guard let t = torqueNm, let bw = bodyWeight, bw > 0 else { return nil }
        return t / bw
    }
}

/// Dados clínicos e antropométricos do paciente (salvos em patients.json e exibidos no relatório).
struct PatientInfo: Codable, Equatable {
    var age = ""
    var sex = ""
    var dominance = ""
    var injuredSide = ""
    var bodyWeight = ""
    var diagnosis = ""
    var notes = ""
    var leverArms: [String: Double] = [:]
    var positions: [String: String] = [:]

    init(age: String = "",
         sex: String = "",
         dominance: String = "",
         injuredSide: String = "",
         bodyWeight: String = "",
         diagnosis: String = "",
         notes: String = "",
         leverArms: [String: Double] = [:],
         positions: [String: String] = [:]) {
        self.age = age
        self.sex = sex
        self.dominance = dominance
        self.injuredSide = injuredSide
        self.bodyWeight = bodyWeight
        self.diagnosis = diagnosis
        self.notes = notes
        self.leverArms = leverArms
        self.positions = positions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        age = try c.decodeIfPresent(String.self, forKey: .age) ?? ""
        sex = try c.decodeIfPresent(String.self, forKey: .sex) ?? ""
        dominance = try c.decodeIfPresent(String.self, forKey: .dominance) ?? ""
        injuredSide = try c.decodeIfPresent(String.self, forKey: .injuredSide) ?? ""
        bodyWeight = try c.decodeIfPresent(String.self, forKey: .bodyWeight) ?? ""
        diagnosis = try c.decodeIfPresent(String.self, forKey: .diagnosis) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        leverArms = try c.decodeIfPresent([String: Double].self, forKey: .leverArms) ?? [:]
        positions = try c.decodeIfPresent([String: String].self, forKey: .positions) ?? [:]
    }

    var bodyWeightValue: Double? {
        let v = Double(bodyWeight.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        return (v ?? 0) > 0 ? v : nil
    }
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

    var leverArmCm: Double? {
        (rightTrials + leftTrials).last { ($0.leverArmCm ?? 0) > 0 }?.leverArmCm
    }
    var position: String? {
        (rightTrials + leftTrials).last { !($0.position ?? "").trimmingCharacters(in: .whitespaces).isEmpty }?.position
    }
    var maxPainRight: Int? { rightTrials.compactMap(\.pain).max() }
    var maxPainLeft: Int? { leftTrials.compactMap(\.pain).max() }

    var asymmetry: Double? {
        guard let r = right, let l = left, max(r, l) > 0 else { return nil }
        return (1 - min(r, l) / max(r, l)) * 100
    }
    var weakSide: String? {
        guard let r = right, let l = left, r != l else { return nil }
        return r < l ? "D" : "E"
    }
    /// Limb Symmetry Index (%): (lado acometido / lado não acometido) × 100.
    func lsi(injuredSide: String) -> Double? {
        guard let r = right, let l = left else { return nil }
        if injuredSide == "Direito", l > 0 { return (r / l) * 100 }
        if injuredSide == "Esquerdo", r > 0 { return (l / r) * 100 }
        return nil
    }
    func nPerKg(_ kg: Double?) -> Double? {
        guard let kg, let bw = bodyWeight, bw > 0 else { return nil }
        return kg * Trial.g / bw
    }
    func torqueNm(_ kg: Double?) -> Double? {
        guard let kg, let cm = leverArmCm, cm > 0 else { return nil }
        return kg * Trial.g * (cm / 100.0)
    }
    func torquePerKg(_ kg: Double?) -> Double? {
        guard let t = torqueNm(kg), let bw = bodyWeight, bw > 0 else { return nil }
        return t / bw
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
        migratePatientsFromTrials()
    }

    /// Garante que pacientes antigos (salvos só em trials.json) apareçam cadastrados com o último peso usado.
    private func migratePatientsFromTrials() {
        var changed = false
        var updated = patients
        for t in trials {
            let name = t.patient.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, name != "Sem nome" else { continue }
            var info = updated[name] ?? PatientInfo()
            if info.bodyWeight.isEmpty, let bw = t.bodyWeight, bw > 0 {
                info.bodyWeight = String(format: "%.1f", bw)
                changed = true
            }
            if updated[name] == nil {
                updated[name] = info
                changed = true
            } else if changed {
                updated[name] = info
            }
        }
        if changed { patients = updated }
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

    // MARK: - Cadastro de pacientes

    /// Lista ordenada de todos os pacientes cadastrados ou com medições.
    var allPatients: [String] {
        var set = Set(patients.keys.map { $0.trimmingCharacters(in: .whitespaces) })
        for t in trials {
            let n = t.patient.trimmingCharacters(in: .whitespaces)
            if !n.isEmpty { set.insert(n) }
        }
        set.remove("")
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func info(_ patient: String) -> PatientInfo { patients[patient] ?? PatientInfo() }

    func setInfo(_ patient: String, _ i: PatientInfo) {
        let key = patient.trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else { return }
        patients[key] = i
    }

    func registerPatient(_ name: String, info: PatientInfo = PatientInfo()) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        patients[clean] = info
    }

    func renamePatient(from oldName: String, to newName: String) {
        let cleanNew = newName.trimmingCharacters(in: .whitespaces)
        guard !cleanNew.isEmpty, cleanNew != oldName else { return }
        if let existing = patients.removeValue(forKey: oldName) {
            patients[cleanNew] = existing
        }
        for i in trials.indices where trials[i].patient == oldName {
            trials[i].patient = cleanNew
        }
    }

    func deletePatient(_ name: String) {
        patients.removeValue(forKey: name)
        trials.removeAll { $0.patient == name }
    }

    func deleteTrial(id: UUID) {
        trials.removeAll { $0.id == id }
    }

    func deleteSession(for patient: String, on day: Date) {
        let cal = Calendar.current
        trials.removeAll { $0.patient == patient && cal.isDate($0.date, inSameDayAs: day) }
    }

    func resolvedBodyWeight(for patient: String) -> Double? {
        if let v = info(patient).bodyWeightValue { return v }
        return trials(for: patient).first { ($0.bodyWeight ?? 0) > 0 }?.bodyWeight
    }

    // MARK: - Consultas de sessões e resumos

    func trials(for patient: String) -> [Trial] {
        trials.filter { $0.patient == patient }
    }

    func trials(for patient: String, on day: Date?, allSessions: Bool = false) -> [Trial] {
        let list = trials(for: patient)
        if allSessions { return list }
        guard let targetDay = day ?? lastSessionDate(for: patient) else { return [] }
        let cal = Calendar.current
        return list.filter { cal.isDate($0.date, inSameDayAs: targetDay) }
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

    func summaries(for patient: String, on day: Date? = nil, allSessions: Bool = false) -> [TestSummary] {
        let scoped: [Trial]
        if allSessions {
            scoped = trials(for: patient).filter { !$0.isEndurance }.sorted { $0.date < $1.date }
        } else {
            guard let targetDay = day ?? lastSessionDate(for: patient) else { return [] }
            let cal = Calendar.current
            scoped = trials(for: patient)
                .filter { cal.isDate($0.date, inSameDayAs: targetDay) && !$0.isEndurance }
                .sorted { $0.date < $1.date }
        }
        guard !scoped.isEmpty else { return [] }
        let fallbackBW = resolvedBodyWeight(for: patient)
        var tests: [String] = []
        for t in scoped where !tests.contains(t.test) { tests.append(t.test) }
        tests.sort { (testOptions.firstIndex(of: $0) ?? 99) < (testOptions.firstIndex(of: $1) ?? 99) }
        return tests.map { name in
            let matching = scoped.filter { $0.test == name }
            return TestSummary(test: name,
                               rightTrials: matching.filter { $0.side == "D" },
                               leftTrials: matching.filter { $0.side == "E" },
                               bodyWeight: matching.last { $0.bodyWeight != nil }?.bodyWeight ?? fallbackBW)
        }
    }

    /// Testes de resistência da sessão (ou de todas as sessões, se allSessions == true).
    func endurance(for patient: String, on day: Date? = nil, allSessions: Bool = false) -> [Trial] {
        if allSessions {
            return trials(for: patient)
                .filter { $0.isEndurance }
                .sorted { $0.date < $1.date }
        }
        guard let targetDay = day ?? lastSessionDate(for: patient) else { return [] }
        let cal = Calendar.current
        return trials(for: patient)
            .filter { $0.isEndurance && cal.isDate($0.date, inSameDayAs: targetDay) }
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

    /// Resumo da sessão anterior à informada (ou à mais recente, se `before == nil`), para evolução.
    func previousSummaries(for patient: String, before day: Date? = nil) -> (Date, [TestSummary])? {
        let days = sessionDays(for: patient)
        guard days.count >= 2 else { return nil }
        if let day {
            let cal = Calendar.current
            if let idx = days.firstIndex(where: { cal.isDate($0, inSameDayAs: day) }), idx + 1 < days.count {
                let prev = days[idx + 1]
                return (prev, summaries(for: patient, on: prev))
            }
            return nil
        }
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

    /// Exporta CSV do paciente selecionado (ou de todos os pacientes, se `patient == nil`).
    func csvFile(for patient: String? = nil) -> URL {
        let df = ISO8601DateFormatter()
        let source = patient.map { trials(for: $0) } ?? trials
        var s = "paciente,data_hora,tipo,teste,lado,pico_kgf,pico_N,N_por_kg,peso_corporal_kg,braco_alavanca_cm,torque_Nm,torque_Nm_por_kg,dor_EVA,posicao\n"
        for t in source.sorted(by: { $0.date > $1.date }) {
            let nkg = t.nPerKg.map { String(format: "%.3f", $0) } ?? ""
            let bw = t.bodyWeight.map { String(format: "%.1f", $0) } ?? ""
            let lever = t.leverArmCm.map { String(format: "%.1f", $0) } ?? ""
            let tq = t.torqueNm.map { String(format: "%.2f", $0) } ?? ""
            let tqKg = t.torquePerKg.map { String(format: "%.3f", $0) } ?? ""
            let pain = t.pain.map(String.init) ?? ""
            let pos = (t.position ?? "").replacingOccurrences(of: ",", with: ";").replacingOccurrences(of: "\n", with: " ")
            let name = t.patient.replacingOccurrences(of: ",", with: " ")
            let kind = t.isEndurance ? "resistencia" : "forca_maxima"
            s += "\(name),\(df.string(from: t.date)),\(kind),\(t.test),\(t.side),"
            s += String(format: "%.2f,%.1f,", t.peak, t.peakN)
            s += "\(nkg),\(bw),\(lever),\(tq),\(tqKg),\(pain),\(pos)\n"
        }
        let suffix = patient.map { "_" + $0.replacingOccurrences(of: " ", with: "_") } ?? "_todos"
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("dinamometria\(suffix).csv")
        try? s.write(to: out, atomically: true, encoding: .utf8)
        return out
    }

    // MARK: - Backup e restauração (arquivo único JSON)

    struct BackupPayload: Codable {
        var version: Int = 1
        var exportedAt: Date = Date()
        var patients: [String: PatientInfo]
        var trials: [Trial]
    }

    func exportBackupFile() -> URL? {
        let payload = BackupPayload(patients: patients, trials: trials)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        guard let data = try? enc.encode(payload) else { return nil }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let name = "Dinamometro_Backup_\(df.string(from: Date())).json"
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: out, options: .atomic)
            return out
        } catch {
            return nil
        }
    }

    @discardableResult
    func importBackup(from url: URL, replace: Bool) throws -> (patients: Int, trials: Int) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let payload = try JSONDecoder().decode(BackupPayload.self, from: data)
        if replace {
            patients = payload.patients
            trials = payload.trials.sorted { $0.date > $1.date }
            return (payload.patients.count, payload.trials.count)
        } else {
            var mergedPatients = patients
            for (k, v) in payload.patients {
                if mergedPatients[k] == nil {
                    mergedPatients[k] = v
                }
            }
            let existingIds = Set(trials.map(\.id))
            let newTrials = payload.trials.filter { !existingIds.contains($0.id) }
            patients = mergedPatients
            trials = (trials + newTrials).sorted { $0.date > $1.date }
            return (payload.patients.count, newTrials.count)
        }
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
        let today: [(String, String, [Double], Double?, Int?)] = [
            ("Abdução quadril", "D", [21.1, 21.8, 21.5], 42, 0), ("Abdução quadril", "E", [16.9, 17.4, 17.0], 42, 2),
            ("Adução quadril", "D", [19.6, 20.3], 42, 0), ("Adução quadril", "E", [18.8, 19.5], 42, 0),
            ("Extensão joelho", "D", [37.5, 38.2, 37.9], 36, 0), ("Extensão joelho", "E", [36.1, 36.9, 36.4], 36, 3),
            ("Flexão joelho", "D", [21.0, 21.6], 36, 0), ("Flexão joelho", "E", [18.2, 18.9], 36, 1),
            ("RE ombro", "D", [11.0, 11.3], 28, 0), ("RE ombro", "E", [10.5, 10.8], 28, 0),
            ("RI ombro", "D", [15.2, 15.6], 28, 0), ("RI ombro", "E", [15.0, 15.3], 28, 0),
            ("Flexão plantar", "D", [42.0, 43.1], nil, 0), ("Flexão plantar", "E", [38.5, 39.0], nil, 0)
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
        for (test, side, peaks, lever, pain) in today {
            for p in peaks {
                out.append(Trial(date: now, patient: n, test: test, side: side, peak: p,
                                 bodyWeight: 62, curve: curve(p), pain: pain, leverArmCm: lever))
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
                                   injuredSide: "Esquerdo", bodyWeight: "62",
                                   diagnosis: "Dor patelofemoral à esquerda",
                                   notes: "Reavaliação após 3 semanas de fortalecimento. Manter foco em abdutores e extensores do quadril à esquerda.",
                                   leverArms: ["Abdução quadril": 42, "Extensão joelho": 36, "Flexão joelho": 36])]
    }
}
