import SwiftUI
import Charts

/// Controla uma gravação: contagem 3-2-1, captura, sinais sonoros/táteis e fim automático.
final class Recorder: ObservableObject {
    enum Phase { case idle, countdown, recording, done }

    @Published var phase: Phase = .idle
    @Published var countdown = 3
    @Published var elapsed: Double = 0
    @Published private(set) var peak: Double = 0
    @Published private(set) var curve: [[Double]] = []
    @Published var restRemaining: Int = 0

    private(set) var total: Double = 5
    private var enduranceCycle: (on: Double, off: Double)?
    private var wasPulling = true
    private var t0: Double?
    private var started: Date?
    private var timer: Timer?
    private var restTimer: Timer?

    func start(total: Double, enduranceOn: Double? = nil, enduranceOff: Double? = nil) {
        cancelRest()
        self.total = total
        if let on = enduranceOn, let off = enduranceOff {
            self.enduranceCycle = (on, off)
        } else {
            self.enduranceCycle = nil
        }
        wasPulling = true
        peak = 0
        curve = []
        t0 = nil
        elapsed = 0
        countdown = 3
        phase = .countdown
        CueFeedback.countdownTick()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { return }
            self.countdown -= 1
            if self.countdown <= 0 {
                t.invalidate()
                self.beginRecording()
            } else {
                CueFeedback.countdownTick()
            }
        }
    }

    private func beginRecording() {
        started = Date()
        phase = .recording
        wasPulling = true
        CueFeedback.pullStart()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self, let s = self.started else { return }
            self.elapsed = Date().timeIntervalSince(s)
            if let cyc = self.enduranceCycle {
                let cycleLen = cyc.on + cyc.off
                let inCycle = self.elapsed.truncatingRemainder(dividingBy: cycleLen)
                let pulling = inCycle < cyc.on
                if pulling != self.wasPulling {
                    self.wasPulling = pulling
                    if pulling { CueFeedback.pullStart() } else { CueFeedback.releaseCue() }
                }
            }
            if self.elapsed >= self.total {
                t.invalidate()
                self.phase = .done
                CueFeedback.finish()
            }
        }
    }

    func stopEarly() {
        timer?.invalidate()
        phase = curve.isEmpty ? .idle : .done
        if phase == .done { CueFeedback.finish() }
    }

    func reset() {
        timer?.invalidate()
        phase = .idle
        curve = []
        peak = 0
        elapsed = 0
    }

    func startRest(seconds: Int) {
        cancelRest()
        guard seconds > 0 else { return }
        restRemaining = seconds
        restTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { return }
            self.restRemaining -= 1
            if self.restRemaining <= 0 {
                t.invalidate()
                self.restRemaining = 0
                CueFeedback.restDone()
            }
        }
    }

    func cancelRest() {
        restTimer?.invalidate()
        restTimer = nil
        restRemaining = 0
    }

    func feed(t: Double, kg: Double) {
        guard phase == .recording else { return }
        if t0 == nil { t0 = t }
        curve.append([t - (t0 ?? t), kg])
        if kg > peak { peak = kg }
    }
}

/// Tela cheia de gravação.
struct RecordView: View {
    @ObservedObject var scale: ScaleManager
    @ObservedObject var store: TrialStore
    @ObservedObject var rec: Recorder
    let patient: String
    let bodyWeight: Double?
    @Binding var test: String
    @Binding var side: String
    @Binding var battery: EvaluationBattery?
    @Environment(\.dismiss) private var dismiss

    @AppStorage("recMode") private var mode = "max"
    @AppStorage("recDuration") private var duration = 5
    @AppStorage("recReps") private var reps = 3
    @AppStorage("recOn") private var onTime = 5
    @AppStorage("recOff") private var offTime = 5
    @AppStorage("recRest") private var restSeconds = 30
    @AppStorage("soundCues") private var soundCues = true

    @State private var leverArmText = ""
    @State private var positionText = ""
    @State private var painEVA: Int? = nil
    @State private var showProtocol = false
    @State private var showGuide = false
    @State private var trialToDelete: Trial?

    private var busy: Bool { rec.phase == .countdown || rec.phase == .recording }
    private var total: Double {
        mode == "max" ? Double(duration) : Double(reps * onTime + (reps - 1) * offTime)
    }

    private var leverArmCm: Double? {
        let v = Double(leverArmText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        return (v ?? 0) > 0 ? v : nil
    }

    private var savedTodayForCurrent: [Trial] {
        let cal = Calendar.current
        return store.trials(for: patient)
            .filter {
                $0.test == test && $0.side == side && cal.isDateInToday($0.date)
                    && ($0.isEndurance == (mode == "endurance"))
            }
            .sorted { $0.date < $1.date }
    }

    private var oppositeSideHasTrialToday: Bool {
        let other = side == "D" ? "E" : "D"
        let cal = Calendar.current
        return store.trials(for: patient).contains {
            $0.test == test && $0.side == other && cal.isDateInToday($0.date)
                && ($0.isEndurance == (mode == "endurance"))
        }
    }

    private var nextBatteryTest: String? {
        guard let b = battery, let idx = b.tests.firstIndex(of: test), idx + 1 < b.tests.count else { return nil }
        return b.tests[idx + 1]
    }

    private var attemptsToday: Int { savedTodayForCurrent.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if !busy && rec.phase != .done {
                        if let b = battery {
                            batteryCard(b)
                        }
                        if scale.connected && scale.current >= 0.5 {
                            tareWarningBanner
                        }
                        if rec.restRemaining > 0 {
                            restBanner
                        }
                        controls
                        if !savedTodayForCurrent.isEmpty {
                            savedAttemptsCard
                        }
                    }
                    header
                    chart
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 230)
                    if rec.phase == .done { resultBox }
                    actions
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(patient)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Fechar") {
                        rec.cancelRest()
                        rec.reset()
                        dismiss()
                    }
                    .disabled(busy)
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showGuide = true
                    } label: {
                        Image(systemName: "questionmark.circle")
                    }
                    .disabled(busy)
                    Button {
                        soundCues.toggle()
                    } label: {
                        Image(systemName: soundCues ? "speaker.wave.2.fill" : "speaker.slash")
                    }
                    .disabled(busy)
                    Button("Tarar") { scale.doTare() }.disabled(busy)
                }
            }
            .sheet(isPresented: $showGuide) {
                TestGuideSheet(selectedTest: test)
            }
            .confirmationDialog(
                trialToDelete.map { "Apagar tentativa de \(Fmt.kg($0.peak)) kgf?" } ?? "Apagar tentativa?",
                isPresented: Binding(
                    get: { trialToDelete != nil },
                    set: { if !$0 { trialToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Apagar", role: .destructive) {
                    if let t = trialToDelete { store.deleteTrial(id: t.id) }
                    trialToDelete = nil
                }
            }
        }
        .tint(Theme.brand)
        .onAppear {
            loadProtocolForCurrentTest()
            if ProcessInfo.processInfo.arguments.contains("-demoRecord") {
                startRecording()
            }
        }
        .onChange(of: test) { _ in
            loadProtocolForCurrentTest()
        }
    }

    private func startRecording() {
        painEVA = nil
        if mode == "endurance" {
            rec.start(total: total, enduranceOn: Double(onTime), enduranceOff: Double(offTime))
        } else {
            rec.start(total: total)
        }
    }

    private func loadProtocolForCurrentTest() {
        let info = store.info(patient)
        if let cm = info.leverArms[test], cm > 0 {
            leverArmText = String(format: "%.1f", cm)
        } else {
            leverArmText = ""
        }
        positionText = info.positions[test] ?? ""
    }

    private func saveProtocolForCurrentTest() {
        guard patient != "Sem nome" else { return }
        var info = store.info(patient)
        if let cm = leverArmCm {
            info.leverArms[test] = cm
        } else {
            info.leverArms.removeValue(forKey: test)
        }
        let pos = positionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pos.isEmpty {
            info.positions[test] = pos
        } else {
            info.positions.removeValue(forKey: test)
        }
        store.setInfo(patient, info)
    }

    // MARK: - Bateria pronta (sequência guiada)

    private func batteryStatus(for testName: String) -> (right: Bool, left: Bool) {
        let cal = Calendar.current
        let today = store.trials(for: patient).filter { $0.test == testName && cal.isDateInToday($0.date) && !$0.isEndurance }
        return (today.contains { $0.side == "D" }, today.contains { $0.side == "E" })
    }

    private func batteryCard(_ b: EvaluationBattery) -> some View {
        let idx = b.tests.firstIndex(of: test) ?? 0
        let doneCount = b.tests.filter {
            let st = batteryStatus(for: $0)
            return st.right && st.left
        }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(b.name, systemImage: b.icon)
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.brand)
                Spacer()
                Text("\(doneCount)/\(b.tests.count) completos")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Button("Sair") { battery = nil }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(b.tests.enumerated()), id: \.offset) { i, name in
                        let st = batteryStatus(for: name)
                        let both = st.right && st.left
                        let one = st.right || st.left
                        let isCurrent = name == test
                        Button {
                            test = name
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: both ? "checkmark.circle.fill" : (one ? "circle.lefthalf.filled" : "circle"))
                                    .font(.caption2)
                                    .foregroundStyle(both ? Theme.good : (one ? Theme.warn : .secondary))
                                Text("\(i + 1). \(name)")
                                    .font(.caption2.weight(isCurrent ? .bold : .regular))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(isCurrent ? Theme.brandSoft : Color(.tertiarySystemGroupedBackground), in: Capsule())
                            .overlay(Capsule().stroke(isCurrent ? Theme.brand : Color.clear, lineWidth: 1.2))
                            .foregroundStyle(isCurrent ? Theme.brand : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack {
                Button {
                    if idx > 0 { test = b.tests[idx - 1] }
                } label: {
                    Label("Anterior", systemImage: "chevron.left")
                }
                .disabled(idx == 0)
                Spacer()
                Text("Teste \(idx + 1) de \(b.tests.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    if idx + 1 < b.tests.count { test = b.tests[idx + 1] }
                } label: {
                    Label("Próximo", systemImage: "chevron.right")
                }
                .disabled(idx + 1 >= b.tests.count)
            }
            .font(.caption.bold())
        }
        .card()
    }

    // MARK: - Banners de segurança e descanso

    private var tareWarningBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warn)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "Pré-carga detectada (%.1f kgf)", scale.current))
                    .font(.caption.bold())
                Text("Zere a balança antes de iniciar para evitar erro na leitura.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Tarar") { scale.doTare() }
                .buttonStyle(.borderedProminent)
                .tint(Theme.warn)
                .controlSize(.small)
        }
        .padding(12)
        .background(Theme.warn.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
    }

    private var restBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "timer")
                .foregroundStyle(Theme.brand)
            Text("Descanso entre tentativas: \(rec.restRemaining) s")
                .font(.subheadline.bold())
                .monospacedDigit()
            Spacer()
            Button("Pular") { rec.cancelRest() }
                .font(.caption.bold())
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(12)
        .background(Theme.brandSoft, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Tentativas já gravadas hoje (com exclusão direta)

    private var savedAttemptsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tentativas salvas hoje (\(side == "D" ? "Dir" : "Esq")) — toque no × para apagar")
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(savedTodayForCurrent.enumerated()), id: \.element.id) { idx, t in
                        HStack(spacing: 6) {
                            Text("#\(idx + 1) \(Fmt.kg(t.peak)) kgf")
                                .font(.caption.bold())
                                .monospacedDigit()
                            if let p = t.pain {
                                Text("EVA \(p)")
                                    .font(.caption2)
                                    .foregroundStyle(TestProtocol.painColor(p))
                            }
                            Button {
                                trialToDelete = t
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(Theme.bad)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                    }
                }
            }
        }
        .card()
    }

    // MARK: - Partes

    private var controls: some View {
        VStack(spacing: 10) {
            HStack {
                Picker("Teste", selection: $test) {
                    ForEach(testOptions, id: \.self) { Text($0) }
                }
                .pickerStyle(.menu)
                Spacer()
                Picker("Lado", selection: $side) {
                    Text("Direito").tag("D")
                    Text("Esquerdo").tag("E")
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
            }
            Picker("Modo", selection: $mode) {
                Text("Força máxima").tag("max")
                Text("Resistência").tag("endurance")
            }
            .pickerStyle(.segmented)
            if mode == "max" {
                Stepper("Duração: \(duration) s", value: $duration, in: 3...10)
                Stepper(restSeconds == 0 ? "Descanso entre tentativas: desligado" : "Descanso entre tentativas: \(restSeconds) s",
                        value: $restSeconds, in: 0...90, step: 15)
            } else {
                Stepper("Repetições: \(reps)", value: $reps, in: 2...10)
                Stepper("Contração: \(onTime) s", value: $onTime, in: 3...10)
                Stepper("Descanso: \(offTime) s", value: $offTime, in: 2...15)
            }

            Divider()
            DisclosureGroup(isExpanded: $showProtocol) {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Braço de alavanca (cm) — calcula Torque (N·m)")
                            .font(.caption).foregroundStyle(.secondary)
                        HStack {
                            TextField("Ex.: 36", text: $leverArmText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: leverArmText) { _ in saveProtocolForCurrentTest() }
                            Text("cm").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Posição / ângulo articular")
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            if let suggestion = TestProtocol.defaultPositions[test], positionText != suggestion {
                                Button("Usar padrão") {
                                    positionText = suggestion
                                    saveProtocolForCurrentTest()
                                }
                                .font(.caption2.bold())
                            }
                        }
                        TextField(TestProtocol.defaultPositions[test] ?? "Ex.: Sentado, 60°, cinta rígida",
                                  text: $positionText)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: positionText) { _ in saveProtocolForCurrentTest() }
                    }
                }
                .padding(.top, 6)
            } label: {
                HStack {
                    Text("Protocolo (alavanca e posição)")
                    Spacer()
                    if let cm = leverArmCm {
                        Text(String(format: "%.0f cm", cm))
                            .font(.caption.bold())
                            .foregroundStyle(Theme.brand)
                    }
                }
            }
        }
        .font(.subheadline)
        .card()
    }

    private var cue: (String, Color)? {
        guard rec.phase == .recording else { return nil }
        if mode == "max" { return ("PUXE!", Theme.bad) }
        let cycle = Double(onTime + offTime)
        let inCycle = rec.elapsed.truncatingRemainder(dividingBy: cycle)
        let rep = Int(rec.elapsed / cycle) + 1
        return inCycle < Double(onTime)
            ? ("PUXE! \(min(rep, reps))/\(reps)", Theme.bad)
            : ("SOLTE", Theme.good)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(test) · \(side == "D" ? "Direito" : "Esquerdo")").font(.headline)
                Text(mode == "max"
                     ? "Força máxima · tentativa \(attemptsToday + (rec.phase == .done ? 0 : 1))"
                     : "Resistência · \(reps) repetições")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if rec.phase == .countdown {
                Text("\(rec.countdown)")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.warn)
            } else if let c = cue {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(c.0).font(.title2.weight(.heavy)).foregroundStyle(c.1)
                    Text(String(format: "%.0f s restantes", max(0, total - rec.elapsed)))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            } else {
                Text(String(format: "%.1f", scale.current))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.brand)
                    .monospacedDigit()
            }
        }
        .card()
    }

    @ViewBuilder
    private var chart: some View {
        if rec.phase == .recording || rec.phase == .done {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(String(format: "%.1f kgf", rec.phase == .done ? rec.peak : scale.current))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.brand)
                        .monospacedDigit()
                    Spacer()
                    Text(String(format: "Pico %.1f", rec.peak)).font(.headline).foregroundStyle(Theme.bad)
                }
                CurveChart(series: [.init(name: side, curve: rec.curve, color: Theme.brand)],
                           duration: total, peak: rec.peak)
            }
            .card()
        } else {
            let t1 = scale.samples.last?.t ?? 10
            let yMax = max(5, (scale.samples.map(\.kg).max() ?? 0) * 1.2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Ao vivo · ajuste a posição e toque em Iniciar")
                    .font(.caption).foregroundStyle(.secondary)
                Chart(scale.samples) {
                    LineMark(x: .value("t", $0.t), y: .value("kgf", $0.kg))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Theme.brand)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                }
                .chartXScale(domain: (t1 - 10)...t1)
                .chartYScale(domain: 0...yMax)
                .chartXAxis(.hidden)
            }
            .card()
        }
    }

    private var resultBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            if mode == "endurance", let e = Metrics.endurance(rec.curve) {
                metricRow([("Repetições", "\(e.reps.count)"),
                           ("Média", Fmt.kg(e.meanForce) + " kgf"),
                           ("Queda", String(format: "%.0f%%", e.drop))])
                metricRow([("Contração", String(format: "%.1f s", e.contractionTime)),
                           ("Tempo total", String(format: "%.0f s", e.totalTime)),
                           ("RFD*", e.rfd.map { String(format: "%.0f kgf/s", $0) } ?? "–")])
            } else if let m = Metrics.compute(rec.curve) {
                metricRow([("Pico", Fmt.kg(m.peak) + " kgf"),
                           ("Média", Fmt.kg(m.meanForce) + " kgf"),
                           ("Até o pico", String(format: "%.1f s", m.timeToPeak))])
                metricRow([("Contração", String(format: "%.1f s", m.contractionTime)),
                           ("Fadiga", String(format: "%.0f%%", m.fatigue)),
                           ("RFD*", m.rfd.map { String(format: "%.0f kgf/s", $0) } ?? "–")])
            }
            if let cm = leverArmCm {
                let tq = rec.peak * Trial.g * (cm / 100.0)
                let tqKg = bodyWeight.map { bw -> String in
                    bw > 0 ? String(format: "%.2f N·m/kg", tq / bw) : "–"
                } ?? "–"
                metricRow([("Alavanca", String(format: "%.0f cm", cm)),
                           ("Torque", String(format: "%.1f N·m", tq)),
                           ("Torque/kg", tqKg)])
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Dor durante o teste (EVA 0–10)")
                        .font(.caption.bold())
                    Spacer()
                    if let p = painEVA {
                        Text(p == 0 ? "0 · Sem dor" : "EVA \(p)/10")
                            .font(.caption.bold())
                            .foregroundStyle(TestProtocol.painColor(p))
                    } else {
                        Text("Opcional")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(0...10, id: \.self) { v in
                            let selected = painEVA == v
                            Button {
                                painEVA = selected ? nil : v
                            } label: {
                                Text("\(v)")
                                    .font(.caption.bold())
                                    .frame(width: 28, height: 28)
                                    .background(selected ? TestProtocol.painColor(v) : Color(.tertiarySystemGroupedBackground),
                                                in: Circle())
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Text("* RFD estimada (a balança envia ~7 leituras/s).")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .card()
    }

    private func metricRow(_ items: [(String, String)]) -> some View {
        HStack {
            ForEach(items.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    Text(items[i].1).font(.subheadline.bold()).monospacedDigit()
                    Text(items[i].0).font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch rec.phase {
        case .idle:
            Button { startRecording() } label: {
                Label("Iniciar", systemImage: "play.fill")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!scale.connected)
            if !scale.connected {
                Text("Ligue a balança para começar.").font(.caption).foregroundStyle(.secondary)
            }
        case .countdown, .recording:
            Button(role: .destructive) { rec.stopEarly() } label: {
                Label("Parar", systemImage: "stop.fill")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.bad)
        case .done:
            HStack(spacing: 10) {
                Button {
                    painEVA = nil
                    rec.reset()
                } label: {
                    Text("Descartar").frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                Button {
                    save()
                    rec.reset()
                    if mode == "max" && restSeconds > 0 { rec.startRest(seconds: restSeconds) }
                } label: {
                    Text("Salvar").frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                if let nextTest = nextBatteryTest, oppositeSideHasTrialToday {
                    Button {
                        save()
                        test = nextTest
                        rec.reset()
                    } label: {
                        Text("Salvar e próximo")
                            .bold().frame(maxWidth: .infinity).padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        save()
                        side = side == "D" ? "E" : "D"
                        rec.reset()
                    } label: {
                        Text("Salvar e ir p/ \(side == "D" ? "Esq" : "Dir")")
                            .bold().frame(maxWidth: .infinity).padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .font(.subheadline)
        }
    }

    private func save() {
        saveProtocolForCurrentTest()
        let pos = positionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = Trial(patient: patient,
                      test: test,
                      side: side,
                      peak: rec.peak,
                      bodyWeight: bodyWeight,
                      curve: rec.curve,
                      kind: mode == "endurance" ? "endurance" : nil,
                      pain: painEVA,
                      leverArmCm: leverArmCm,
                      position: pos.isEmpty ? nil : pos)
        store.trials.insert(t, at: 0)
        painEVA = nil
    }
}
