import SwiftUI
import Charts
import UIKit

final class Recorder: ObservableObject {
    @Published var active = false
    @Published var remaining = 0
    @Published private(set) var peak: Double = 0
    @Published private(set) var curve: [[Double]] = []
    private var t0: Double?

    func begin() {
        peak = 0
        curve = []
        t0 = nil
        active = true
    }

    func feed(t: Double, kg: Double) {
        guard active else { return }
        if t0 == nil { t0 = t }
        curve.append([t - (t0 ?? t), kg])
        if kg > peak { peak = kg }
    }

    func end() { active = false }
}

let testOptions = [
    "Abdução quadril", "Adução quadril", "Extensão quadril", "Flexão quadril",
    "RE quadril", "RI quadril", "Extensão joelho", "Flexão joelho",
    "RE ombro", "RI ombro", "Abdução ombro", "Flexão plantar", "Preensão palmar"
]

enum Route: Hashable { case summary, settings }

struct ContentView: View {
    @StateObject private var scale = ScaleManager()
    @StateObject private var store = TrialStore()
    @StateObject private var rec = Recorder()

    @AppStorage("patient") private var patient = ""
    @AppStorage("bodyWeight") private var bodyWeightText = ""
    @State private var test = testOptions[0]
    @State private var side = "D"
    @State private var duration = 5
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var confirmClear = false
    @State private var showDebug = false
    @State private var path: [Route] = []
    @ObservedObject private var logo = LogoStore.shared

    private var bodyWeight: Double? {
        Double(bodyWeightText.replacingOccurrences(of: ",", with: "."))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        liveCard
                        chartCard
                        setupCard
                        recordCard.id("record")
                        resultsCard.id("results")
                        debugCard
                    }
                    .padding()
                }
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("-showLastTrial") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            proxy.scrollTo("record", anchor: .center)
                        }
                    }
                    if ProcessInfo.processInfo.arguments.contains("-showResults") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            proxy.scrollTo("results", anchor: .top)
                        }
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Dinamômetro")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if let img = logo.image {
                        Image(uiImage: img).resizable().scaledToFit().frame(height: 28)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { path.append(.settings) } label: { Image(systemName: "gearshape") }
                }
            }
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .summary: SummaryView(store: store, patient: currentPatient)
                case .settings: SettingsView()
                }
            }
        }
        .tint(Theme.brand)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-showSummary") { path = [.summary] }
            if args.contains("-showLastTrial") {
                lastTrial = store.trials.last { $0.test == "Abdução quadril" && $0.side == "E" }
            }
            if args.contains("-exportDemoPDF") {
                let dest = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("relatorio_demo.pdf")
                _ = ReportBuilder.makePDF(ReportData(patient: currentPatient,
                                                     date: store.lastSessionDate(for: currentPatient) ?? Date(),
                                                     info: store.info(currentPatient),
                                                     summaries: store.summaries(for: currentPatient),
                                                     previous: store.previousSummaries(for: currentPatient),
                                                     logo: LogoStore.shared.image), to: dest,
                                          pngDir: dest.deletingLastPathComponent())
            }
            let r = rec
            scale.onSample = { [weak r] t, kg in r?.feed(t: t, kg: kg) }
        }
        .sheet(isPresented: $showShare) {
            if let url = shareURL { ActivityView(items: [url]) }
        }
    }

    // MARK: - Leitura ao vivo

    private var liveCard: some View {
        VStack(spacing: 8) {
            Text(scale.status)
                .font(.footnote)
                .foregroundStyle(scale.connected ? Theme.good : .secondary)

            Text(String(format: "%.1f", scale.current))
                .font(.system(size: 76, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.brand)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(String(format: "kgf · %.1f Hz", scale.hz))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack {
                stat(String(format: "%.1f", scale.peak), "Pico kgf")
                stat(String(format: "%.0f", scale.peak * Trial.g), "Pico N")
                stat(bodyWeight.map { String(format: "%.2f", scale.peak * Trial.g / $0) } ?? "–", "N/kg")
            }

            HStack {
                Button("Tarar") { scale.doTare() }
                    .buttonStyle(.bordered)
                Button("Zerar pico") { scale.resetPeak() }
                    .buttonStyle(.bordered)
                Button("Reconectar") { scale.startScan() }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Gráfico

    private var chartCard: some View {
        let t1 = scale.samples.last?.t ?? 10
        let yMax = max(5, (scale.samples.map(\.kg).max() ?? 0) * 1.2)
        return VStack(alignment: .leading, spacing: 6) {
        Text("Força ao vivo (últimos 10 s)").font(.caption).foregroundStyle(.secondary)
        Chart(scale.samples) {
            AreaMark(x: .value("Tempo (s)", $0.t), y: .value("kgf", $0.kg))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [Theme.brand.opacity(0.35), Theme.brand.opacity(0.02)],
                                                startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Tempo (s)", $0.t), y: .value("kgf", $0.kg))
                .interpolationMethod(.monotone)
                .foregroundStyle(Theme.brand)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
        }
        .chartXScale(domain: (t1 - 10)...t1)
        .chartYScale(domain: 0...yMax)
        .chartXAxis(.hidden)
        .frame(height: 170)
        }
        .card()
    }

    // MARK: - Curva da gravação

    @State private var lastTrial: Trial?

    @ViewBuilder
    private var recordCard: some View {
        if rec.active {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Gravando \(test) · \(side)", systemImage: "record.circle")
                        .font(.subheadline.bold()).foregroundStyle(Theme.bad)
                    Spacer()
                    Text("\(rec.remaining) s").font(.title3.bold()).monospacedDigit()
                }
                CurveChart(series: [.init(name: side, curve: rec.curve, color: Theme.brand)],
                           duration: Double(duration), peak: rec.peak)
                    .frame(height: 200)
            }
            .card()
        } else if let t = lastTrial {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Última tentativa: \(t.test) · \(t.side)").font(.subheadline.bold())
                    Spacer()
                    Text("\(Fmt.kg(t.peak)) kgf").font(.title3.bold()).foregroundStyle(Theme.brand)
                }
                CurveChart(series: [.init(name: t.side, curve: t.curve, color: Theme.brand)],
                           duration: Double(duration), peak: t.peak)
                    .frame(height: 200)
            }
            .card()
        }
    }

    // MARK: - Configuração do teste

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Paciente", text: $patient)
                .textFieldStyle(.roundedBorder)
            TextField("Peso corporal (kg)", text: $bodyWeightText)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)

            DisclosureGroup("Dados clínicos (opcional)") {
                VStack(spacing: 8) {
                    TextField("Idade", text: infoBinding(\.age))
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                    Picker("Sexo", selection: infoBinding(\.sex)) {
                        Text("–").tag(""); Text("Feminino").tag("Feminino"); Text("Masculino").tag("Masculino")
                    }
                    Picker("Membro dominante", selection: infoBinding(\.dominance)) {
                        Text("–").tag(""); Text("Direito").tag("Direito"); Text("Esquerdo").tag("Esquerdo")
                    }
                    TextField("Diagnóstico / queixa", text: infoBinding(\.diagnosis), axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(.top, 6)
            }
            .font(.subheadline)

            Picker("Teste", selection: $test) {
                ForEach(testOptions, id: \.self) { Text($0) }
            }
            .pickerStyle(.menu)

            Picker("Lado", selection: $side) {
                Text("Direito").tag("D")
                Text("Esquerdo").tag("E")
            }
            .pickerStyle(.segmented)

            Stepper("Duração: \(duration) s", value: $duration, in: 3...10)

            Button {
                record()
            } label: {
                Text(rec.active ? "Gravando… \(rec.remaining) s" : "● Gravar tentativa")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(rec.active ? Theme.bad : Theme.brand)
            .disabled(rec.active || !scale.connected)
        }
        .card()
    }

    private func infoBinding(_ kp: WritableKeyPath<PatientInfo, String>) -> Binding<String> {
        Binding(
            get: { store.info(currentPatient)[keyPath: kp] },
            set: { v in
                var i = store.info(currentPatient)
                i[keyPath: kp] = v
                store.setInfo(currentPatient, i)
            })
    }

    private func record() {
        rec.begin()
        rec.remaining = duration
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            rec.remaining -= 1
            if rec.remaining <= 0 {
                timer.invalidate()
                rec.end()
                let name = patient.trimmingCharacters(in: .whitespaces)
                let t = Trial(patient: name.isEmpty ? "Sem nome" : name,
                              test: test, side: side, peak: rec.peak,
                              bodyWeight: bodyWeight, curve: rec.curve)
                store.trials.insert(t, at: 0)
                lastTrial = t
            }
        }
    }

    // MARK: - Resultados

    private var currentPatient: String {
        let n = patient.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Sem nome" : n
    }

    private var resultsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Resultados – \(currentPatient)").font(.headline)

            let list = store.trials(for: currentPatient)
            if list.isEmpty {
                Text("Nenhuma tentativa gravada ainda.")
                    .foregroundStyle(.secondary)
            }
            ForEach(list) { t in
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(t.test) · \(t.side)").font(.subheadline.bold())
                        Text(t.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(String(format: "%.1f kgf", t.peak)).monospacedDigit()
                        if let n = t.nPerKg {
                            Text(String(format: "%.2f N/kg", n)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .contextMenu {
                    Button(role: .destructive) {
                        store.trials.removeAll { $0.id == t.id }
                    } label: { Label("Apagar", systemImage: "trash") }
                }
                Divider()
            }

            Button {
                path.append(.summary)
            } label: {
                Label("Ver resumo e exportar relatório", systemImage: "figure.stand")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.brand)
            .disabled(list.isEmpty)

            HStack {
                Button("Exportar CSV") {
                    shareURL = store.csvFile()
                    showShare = true
                }
                .buttonStyle(.bordered)
                Spacer()
                Button("Apagar deste paciente", role: .destructive) { confirmClear = true }
                    .buttonStyle(.bordered)
            }
            .confirmationDialog("Apagar todas as tentativas de \(currentPatient)?",
                                isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Apagar", role: .destructive) {
                    store.trials.removeAll { $0.patient == currentPatient }
                }
            }
            Text("Toque e segure numa tentativa para apagá-la.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .card()
    }

    // MARK: - Diagnóstico

    private var debugCard: some View {
        DisclosureGroup("Diagnóstico", isExpanded: $showDebug) {
            Text(scale.lastHex.isEmpty ? "Nenhum dado recebido" : scale.lastHex)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
