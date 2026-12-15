import SwiftUI
import Charts
import UIKit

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
    @State private var activeBattery: EvaluationBattery? = nil
    @State private var showRecord = false
    @State private var showGuide = false
    @State private var showPatients = false
    @State private var showNewPatient = false
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var confirmClear = false
    @State private var trialToDelete: Trial?
    @State private var showDebug = false
    @State private var path: [Route] = []
    @ObservedObject private var logo = LogoStore.shared

    private var bodyWeight: Double? {
        let v = Double(bodyWeightText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        return (v ?? 0) > 0 ? v : nil
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        liveCard
                        setupCard
                        chartCard
                        resultsCard.id("results")
                        debugCard
                    }
                    .padding()
                }
                .onAppear {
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
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { showGuide = true } label: { Image(systemName: "book") }
                    Button { path.append(.settings) } label: { Image(systemName: "gearshape") }
                }
            }
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .summary: SummaryView(store: store, patient: currentPatient)
                case .settings: SettingsView(store: store)
                }
            }
        }
        .tint(Theme.brand)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            syncWeightForActivePatient()
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-showSummary") { path = [.summary] }
            if args.contains("-showRecord") { showRecord = true }
            if args.contains("-exportDemoPDF") {
                let dest = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("relatorio_demo.pdf")
                _ = ReportBuilder.makePDF(ReportData(patient: currentPatient,
                                                     date: store.lastSessionDate(for: currentPatient) ?? Date(),
                                                     info: store.info(currentPatient),
                                                     summaries: store.summaries(for: currentPatient),
                                                     previous: store.previousSummaries(for: currentPatient),
                                                     logo: LogoStore.shared.image,
                                                     endurance: store.endurance(for: currentPatient)), to: dest,
                                          pngDir: dest.deletingLastPathComponent())
            }
            let r = rec
            scale.onSample = { [weak r] t, kg in r?.feed(t: t, kg: kg) }
        }
        .fullScreenCover(isPresented: $showRecord) {
            RecordView(scale: scale, store: store, rec: rec, patient: currentPatient,
                       bodyWeight: bodyWeight, test: $test, side: $side, battery: $activeBattery)
        }
        .sheet(isPresented: $showGuide) {
            TestGuideSheet(selectedTest: test)
        }
        .sheet(isPresented: $showPatients) {
            PatientsView(store: store, selectedPatient: $patient) { chosen in
                selectPatient(chosen)
            }
        }
        .sheet(isPresented: $showNewPatient) {
            PatientEditorSheet(store: store, originalName: nil) { savedName in
                selectPatient(savedName)
            }
        }
        .sheet(isPresented: $showShare) {
            if let url = shareURL { ActivityView(items: [url]) }
        }
    }

    private func startBattery(_ b: EvaluationBattery) {
        activeBattery = b
        if let first = b.tests.first { test = first }
        let injured = store.info(currentPatient).injuredSide
        // Começa pelo lado saudável quando há lado acometido definido
        if injured == "Direito" {
            side = "E"
        } else if injured == "Esquerdo" {
            side = "D"
        }
        showRecord = true
    }

    private func selectPatient(_ name: String) {
        patient = name
        let saved = store.info(name).bodyWeight
        if !saved.isEmpty {
            bodyWeightText = saved
        } else if let bw = store.resolvedBodyWeight(for: name) {
            bodyWeightText = String(format: "%.1f", bw)
        } else {
            bodyWeightText = ""
        }
    }

    private func syncWeightForActivePatient() {
        let name = patient.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let saved = store.info(name).bodyWeight
        if !saved.isEmpty {
            bodyWeightText = saved
        } else if !bodyWeightText.isEmpty {
            var info = store.info(name)
            info.bodyWeight = bodyWeightText
            store.setInfo(name, info)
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

            Button {
                activeBattery = nil
                showRecord = true
            } label: {
                Label("Iniciar teste", systemImage: "record.circle")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.brand)

            HStack(spacing: 8) {
                Menu {
                    ForEach(EvaluationBattery.presets) { b in
                        Button {
                            startBattery(b)
                        } label: {
                            Label("\(b.name) (\(b.tests.count) testes)", systemImage: b.icon)
                        }
                    }
                } label: {
                    Label("Bateria pronta", systemImage: "list.bullet.clipboard")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    showGuide = true
                } label: {
                    Label("Guia", systemImage: "book")
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline)

            HStack {
                Button("Tarar") { scale.doTare() }
                    .buttonStyle(.bordered)
                Button("Zerar pico") { scale.resetPeak() }
                    .buttonStyle(.bordered)
                Button("Reconectar") { scale.startScan() }
                    .buttonStyle(.bordered)
            }
            .font(.subheadline)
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

    // MARK: - Configuração do paciente

    private var setupCard: some View {
        let days = store.sessionDays(for: currentPatient)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Paciente").font(.headline)
                Spacer()
                Button {
                    showPatients = true
                } label: {
                    Label("Trocar (\(store.allPatients.count))", systemImage: "person.2")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    showNewPatient = true
                } label: {
                    Label("Novo", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Nome do paciente")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("Ex.: Maria Silva", text: $patient)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: patient) { newName in
                        let clean = newName.trimmingCharacters(in: .whitespaces)
                        if let existing = store.patients[clean], !existing.bodyWeight.isEmpty {
                            bodyWeightText = existing.bodyWeight
                        }
                    }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Peso corporal (kg)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("Ex.: 62,5", text: $bodyWeightText)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: bodyWeightText) { newVal in
                            let clean = patient.trimmingCharacters(in: .whitespaces)
                            guard !clean.isEmpty else { return }
                            var i = store.info(clean)
                            if i.bodyWeight != newVal {
                                i.bodyWeight = newVal
                                store.setInfo(clean, i)
                            }
                        }
                    Text("kg")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if !days.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(Theme.brand)
                    let sCount = days.count == 1 ? "1 sessão salva" : "\(days.count) sessões salvas"
                    Text("\(sCount) · última em \(Fmt.date.string(from: days[0]))")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }

            DisclosureGroup("Dados clínicos (opcional)") {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Idade (anos)")
                            .font(.caption).foregroundStyle(.secondary)
                        TextField("Ex.: 34", text: infoBinding(\.age))
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("Sexo").font(.subheadline)
                        Spacer()
                        Picker("Sexo", selection: infoBinding(\.sex)) {
                            Text("–").tag(""); Text("Feminino").tag("Feminino"); Text("Masculino").tag("Masculino")
                        }
                        .pickerStyle(.menu)
                    }
                    HStack {
                        Text("Membro dominante").font(.subheadline)
                        Spacer()
                        Picker("Membro dominante", selection: infoBinding(\.dominance)) {
                            Text("–").tag(""); Text("Direito").tag("Direito"); Text("Esquerdo").tag("Esquerdo")
                        }
                        .pickerStyle(.menu)
                    }
                    HStack {
                        Text("Lado acometido / lesionado").font(.subheadline)
                        Spacer()
                        Picker("Lado acometido", selection: infoBinding(\.injuredSide)) {
                            Text("Nenhum").tag("")
                            Text("Direito").tag("Direito")
                            Text("Esquerdo").tag("Esquerdo")
                            Text("Bilateral").tag("Bilateral")
                        }
                        .pickerStyle(.menu)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Diagnóstico / queixa principal")
                            .font(.caption).foregroundStyle(.secondary)
                        TextField("Ex.: Dor patelofemoral à esquerda", text: infoBinding(\.diagnosis), axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                .padding(.top, 6)
            }
            .font(.subheadline)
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

    // MARK: - Resultados

    private var currentPatient: String {
        let n = patient.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Sem nome" : n
    }

    private var resultsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Resultados – \(currentPatient)").font(.headline)
                Spacer()
                let totalCount = store.trials(for: currentPatient).count
                if totalCount > 0 {
                    Text("\(totalCount)")
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Theme.brandSoft, in: Capsule())
                        .foregroundStyle(Theme.brand)
                }
            }

            let list = store.trials(for: currentPatient)
            if list.isEmpty {
                Text("Nenhuma tentativa gravada ainda.")
                    .foregroundStyle(.secondary)
            }
            ForEach(list) { t in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(t.test) · \(t.side)\(t.isEndurance ? " · resistência" : "")")
                            .font(.subheadline.bold())
                        HStack(spacing: 6) {
                            Text(Fmt.dateTime.string(from: t.date))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let pain = t.pain {
                                Text("EVA \(pain)")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(TestProtocol.painColor(pain).opacity(0.15), in: Capsule())
                                    .foregroundStyle(TestProtocol.painColor(pain))
                            }
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1f kgf", t.peak))
                            .font(.subheadline.bold())
                            .monospacedDigit()
                        if let tq = t.torqueNm {
                            Text(String(format: "%.1f N·m", tq))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        } else if let n = t.nPerKg {
                            Text(String(format: "%.2f N/kg", n))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    Button(role: .destructive) {
                        trialToDelete = t
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline)
                            .foregroundStyle(Theme.bad)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Apagar tentativa")
                }
                .contextMenu {
                    Button(role: .destructive) {
                        store.deleteTrial(id: t.id)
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
                Menu {
                    Button("CSV deste paciente") {
                        shareURL = store.csvFile(for: currentPatient)
                        showShare = true
                    }
                    Button("CSV de todos os pacientes") {
                        shareURL = store.csvFile(for: nil)
                        showShare = true
                    }
                } label: {
                    Label("Exportar CSV", systemImage: "tablecells")
                }
                .buttonStyle(.bordered)
                .disabled(store.trials.isEmpty)

                Spacer()
                Button("Apagar tudo", role: .destructive) { confirmClear = true }
                    .buttonStyle(.bordered)
                    .disabled(list.isEmpty)
            }
            .confirmationDialog("Apagar todas as tentativas de \(currentPatient)?",
                                isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Apagar todas as tentativas", role: .destructive) {
                    store.trials.removeAll { $0.patient == currentPatient }
                }
            }
            .confirmationDialog(
                trialToDelete.map { "Apagar \($0.test) (\($0.side) · \(Fmt.kg($0.peak)) kgf)?" } ?? "Apagar tentativa?",
                isPresented: Binding(
                    get: { trialToDelete != nil },
                    set: { if !$0 { trialToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Apagar tentativa", role: .destructive) {
                    if let t = trialToDelete { store.deleteTrial(id: t.id) }
                    trialToDelete = nil
                }
            }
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
