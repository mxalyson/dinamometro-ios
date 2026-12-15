import SwiftUI
import Charts

/// Controla uma gravação: contagem 3-2-1, captura e fim automático.
final class Recorder: ObservableObject {
    enum Phase { case idle, countdown, recording, done }

    @Published var phase: Phase = .idle
    @Published var countdown = 3
    @Published var elapsed: Double = 0
    @Published private(set) var peak: Double = 0
    @Published private(set) var curve: [[Double]] = []

    private(set) var total: Double = 5
    private var t0: Double?
    private var started: Date?
    private var timer: Timer?

    func start(total: Double) {
        self.total = total
        peak = 0
        curve = []
        t0 = nil
        elapsed = 0
        countdown = 3
        phase = .countdown
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { return }
            self.countdown -= 1
            if self.countdown <= 0 {
                t.invalidate()
                self.beginRecording()
            }
        }
    }

    private func beginRecording() {
        started = Date()
        phase = .recording
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self, let s = self.started else { return }
            self.elapsed = Date().timeIntervalSince(s)
            if self.elapsed >= self.total {
                t.invalidate()
                self.phase = .done
            }
        }
    }

    func stopEarly() {
        timer?.invalidate()
        phase = curve.isEmpty ? .idle : .done
    }

    func reset() {
        timer?.invalidate()
        phase = .idle
        curve = []
        peak = 0
        elapsed = 0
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
    @Environment(\.dismiss) private var dismiss

    @AppStorage("recMode") private var mode = "max"
    @AppStorage("recDuration") private var duration = 5
    @AppStorage("recReps") private var reps = 3
    @AppStorage("recOn") private var onTime = 5
    @AppStorage("recOff") private var offTime = 5

    private var busy: Bool { rec.phase == .countdown || rec.phase == .recording }
    private var total: Double {
        mode == "max" ? Double(duration) : Double(reps * onTime + (reps - 1) * offTime)
    }

    private var attemptsToday: Int {
        let cal = Calendar.current
        return store.trials(for: patient).filter {
            $0.test == test && $0.side == side && cal.isDateInToday($0.date)
                && ($0.isEndurance == (mode == "endurance"))
        }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if !busy && rec.phase != .done { controls }
                header
                chart
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(minHeight: 240)
                if rec.phase == .done { resultBox }
                actions
            }
            .padding()
            .background(Color(.systemGroupedBackground))
            .navigationTitle(patient)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Fechar") { rec.reset(); dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Tarar") { scale.doTare() }.disabled(busy)
                }
            }
        }
        .tint(Theme.brand)
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-demoRecord") { rec.start(total: total) }
        }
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
            } else {
                Stepper("Repetições: \(reps)", value: $reps, in: 2...10)
                Stepper("Contração: \(onTime) s", value: $onTime, in: 3...10)
                Stepper("Descanso: \(offTime) s", value: $offTime, in: 2...15)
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
        VStack(alignment: .leading, spacing: 6) {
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
            Button { rec.start(total: total) } label: {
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
                Button { rec.reset() } label: {
                    Text("Descartar").frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                Button { save(); rec.reset() } label: {
                    Text("Salvar").frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                Button { save(); side = side == "D" ? "E" : "D"; rec.reset() } label: {
                    Text("Salvar e ir p/ \(side == "D" ? "Esq" : "Dir")")
                        .bold().frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
            }
            .font(.subheadline)
        }
    }

    private func save() {
        let t = Trial(patient: patient, test: test, side: side, peak: rec.peak,
                      bodyWeight: bodyWeight, curve: rec.curve,
                      kind: mode == "endurance" ? "endurance" : nil)
        store.trials.insert(t, at: 0)
    }
}
