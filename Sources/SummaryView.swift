import SwiftUI

/// Barras Esq/Dir de um teste, no estilo "Assimetria de ...".
struct AsymmetryCard: View {
    let s: TestSummary
    var compact = false
    var injuredSide: String = ""

    var body: some View {
        let maxV = max(s.left ?? 0, s.right ?? 0, 0.1)
        let col = Theme.severity(s.asymmetry)
        let lsi = s.lsi(injuredSide: injuredSide)
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(s.test)
                    .font(compact ? .system(size: 11, weight: .semibold) : .headline)
                Spacer()
                if let lsi {
                    Text(String(format: "LSI %.0f%%", lsi))
                        .font(compact ? .system(size: 9, weight: .bold) : .caption.bold())
                        .padding(.horizontal, compact ? 5 : 7)
                        .padding(.vertical, 2)
                        .background(TestProtocol.lsiColor(lsi).opacity(0.15), in: Capsule())
                        .foregroundStyle(TestProtocol.lsiColor(lsi))
                }
                if let a = s.asymmetry {
                    Text(String(format: "%.1f%%", a))
                        .font(compact ? .system(size: 13, weight: .bold) : .title3.bold())
                        .foregroundStyle(col)
                } else {
                    Text("1 lado")
                        .font(compact ? .system(size: 9) : .caption)
                        .foregroundStyle(.secondary)
                }
            }
            bar("Esq", s.left, maxV, weak: s.weakSide == "E", color: col)
            bar("Dir", s.right, maxV, weak: s.weakSide == "D", color: col)
            if let a = s.asymmetry, let w = s.weakSide {
                Text(String(format: "Déficit de %.1f%% no lado %@", a, w == "D" ? "direito" : "esquerdo"))
                    .font(compact ? .system(size: 8) : .caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func bar(_ label: String, _ v: Double?, _ maxV: Double, weak: Bool, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(compact ? .system(size: 9, weight: .medium) : .caption.weight(.medium))
                .foregroundStyle(Theme.brand)
                .frame(width: compact ? 20 : 28, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.brandSoft)
                    if let v {
                        Capsule()
                            .fill(weak ? color : Theme.brand)
                            .frame(width: max(4, g.size.width * v / maxV))
                    }
                }
            }
            .frame(height: compact ? 9 : 14)
            VStack(alignment: .trailing, spacing: 0) {
                Text(v.map { Fmt.kg($0) + " kgf" } ?? "–")
                    .font(compact ? .system(size: 9, weight: .semibold) : .caption.weight(.semibold))
                    .monospacedDigit()
                if let tq = s.torqueNm(v) {
                    Text(String(format: "%.1f N·m", tq))
                        .font(compact ? .system(size: 7) : .caption2)
                        .foregroundStyle(.secondary)
                } else if let n = s.nPerKg(v) {
                    Text(String(format: "%.2f N/kg", n))
                        .font(compact ? .system(size: 7) : .caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: compact ? 58 : 76, alignment: .trailing)
        }
    }
}

struct SummaryView: View {
    enum ReportScope: Hashable {
        case all
        case day(Date)
    }

    @ObservedObject var store: TrialStore
    let patient: String

    @State private var scope: ReportScope = .all
    @State private var initializedScope = false
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var working = false
    @State private var showTrials = false
    @State private var trialToDelete: Trial?
    @State private var confirmDeleteSession = false

    private var notesBinding: Binding<String> {
        Binding(get: { store.info(patient).notes },
                set: { v in var i = store.info(patient); i.notes = v; store.setInfo(patient, i) })
    }

    private func pct(_ v: Double?) -> String {
        guard let v else { return "–" }
        return String(format: "%+.0f%%", v)
    }

    private var sessionDays: [Date] { store.sessionDays(for: patient) }

    private var selectedDay: Date? {
        if case .day(let d) = scope { return d }
        return nil
    }

    private var isAllSessions: Bool {
        if case .all = scope { return true }
        return false
    }

    private var scopeTitle: String {
        switch scope {
        case .all:
            return sessionDays.count > 1 ? "Todas as sessões combinadas (\(sessionDays.count) datas)" : "Todas as medições"
        case .day(let d):
            return "Sessão de \(Fmt.date.string(from: d))"
        }
    }

    var body: some View {
        let info = store.info(patient)
        let list = store.summaries(for: patient, on: selectedDay, allSessions: isAllSessions)
        let enduranceList = store.endurance(for: patient, on: selectedDay, allSessions: isAllSessions)
        let scopedTrials = store.trials(for: patient, on: selectedDay, allSessions: isAllSessions)
        let prev = isAllSessions ? nil : store.previousSummaries(for: patient, before: selectedDay)

        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(patient).font(.title2.bold())
                        Spacer()
                        if let bw = store.resolvedBodyWeight(for: patient) {
                            Text(String(format: "%.1f kg", bw))
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Theme.brandSoft, in: Capsule())
                                .foregroundStyle(Theme.brand)
                        }
                    }

                    if !sessionDays.isEmpty {
                        HStack {
                            Text("Período:")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Picker("Período", selection: $scope) {
                                Text("Todas as sessões (\(sessionDays.count))").tag(ReportScope.all)
                                ForEach(sessionDays, id: \.self) { day in
                                    Text(Fmt.date.string(from: day)).tag(ReportScope.day(day))
                                }
                            }
                            .pickerStyle(.menu)
                            Spacer()
                        }
                        if sessionDays.count > 1 {
                            Text("Escolha uma data específica para ver a evolução ou \"Todas as sessões\" para incluir todos os testes no relatório.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .card()

                if list.isEmpty && enduranceList.isEmpty {
                    Text("Grave tentativas dos dois lados para ver o resumo.")
                        .foregroundStyle(.secondary)
                        .card()
                } else {
                    if !list.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Mapa dos testes").font(.headline)
                            BodyMapView(summaries: list)
                        }
                        .card()
                    }

                    ForEach(list) { s in
                        VStack(alignment: .leading, spacing: 10) {
                            AsymmetryCard(s: s, injuredSide: info.injuredSide)
                            CurveChart(series: [
                                s.bestRight.map { CurveChart.Series(name: "Dir", curve: $0.curve, color: Theme.brand) },
                                s.bestLeft.map { CurveChart.Series(name: "Esq", curve: $0.curve, color: Theme.leftColor) }
                            ].compactMap { $0 })
                            .frame(height: 140)

                            if let cm = s.leverArmCm {
                                let dTq = s.torqueNm(s.right).map { String(format: "%.1f N·m", $0) } ?? "–"
                                let eTq = s.torqueNm(s.left).map { String(format: "%.1f N·m", $0) } ?? "–"
                                Text(String(format: "Torque (alavanca %.0f cm): Dir %@ · Esq %@", cm, dTq, eTq))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if s.maxPainRight != nil || s.maxPainLeft != nil {
                                let dP = s.maxPainRight.map { "\($0)/10" } ?? "–"
                                let eP = s.maxPainLeft.map { "\($0)/10" } ?? "–"
                                Text("Dor relatada (EVA): Dir \(dP) · Esq \(eP)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if let pos = s.position {
                                Text("Posição: \(pos)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            ForEach([("Dir", s.bestRight), ("Esq", s.bestLeft)], id: \.0) { item in
                                if let m = item.1?.metrics {
                                    Text("\(item.0): média \(Fmt.kg(m.meanForce)) kgf · até o pico \(String(format: "%.1f", m.timeToPeak)) s · contração \(String(format: "%.1f", m.contractionTime)) s · fadiga \(String(format: "%.0f", m.fatigue))% · RFD* \(m.rfd.map { String(format: "%.0f", $0) } ?? "–") kgf/s")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .card()
                    }

                    ForEach(enduranceList) { t in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(t.test) · \(t.side) · resistência").font(.headline)
                            CurveChart(series: [.init(name: t.side, curve: t.curve, color: Theme.brand)])
                                .frame(height: 140)
                            if let e = t.enduranceMetrics {
                                Text(String(format: "%d repetições · máx %.1f kgf · média %.1f kgf · queda %.0f%% · total %.0f s",
                                            e.reps.count, e.peak, e.meanForce, e.drop, e.totalTime))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if let pain = t.pain {
                                Text("Dor relatada: EVA \(pain)/10")
                                    .font(.caption2)
                                    .foregroundStyle(TestProtocol.painColor(pain))
                            }
                        }
                        .card()
                    }

                    let imb = Imbalance.highlights(list)
                    if !imb.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Desequilíbrio agonista/antagonista").font(.headline)
                            HStack(spacing: 12) {
                                BodyFigure(front: true, highlights: imb)
                                BodyFigure(front: false, highlights: imb)
                            }
                            .frame(height: 220)
                            Text("Verde = equilibrado · Vermelho = grupo relativamente fraco (referências em Ajustes)")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .card()
                    }

                    let ratios = TrialStore.ratios(list)
                    if !ratios.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Razões agonista/antagonista").font(.headline)
                            ForEach(ratios) { r in
                                HStack {
                                    Text(r.name).font(.subheadline)
                                    Spacer()
                                    Text("D \(r.right.map { String(format: "%.2f", $0) } ?? "–")  ·  E \(r.left.map { String(format: "%.2f", $0) } ?? "–")")
                                        .font(.subheadline.monospacedDigit())
                                }
                            }
                        }
                        .card()
                    }

                    if let prev {
                        let evo = TrialStore.evolution(current: list, previous: prev.1)
                        if !evo.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Evolução desde \(Fmt.date.string(from: prev.0))").font(.headline)
                                ForEach(evo) { e in
                                    HStack {
                                        Text(e.test).font(.subheadline)
                                        Spacer()
                                        Text("D \(pct(e.delta(e.prevRight, e.curRight)))  ·  E \(pct(e.delta(e.prevLeft, e.curLeft)))")
                                            .font(.subheadline.monospacedDigit())
                                    }
                                }
                            }
                            .card()
                        }
                    }

                    if !scopedTrials.isEmpty {
                        DisclosureGroup("Tentativas incluídas (\(scopedTrials.count))", isExpanded: $showTrials) {
                            VStack(spacing: 8) {
                                ForEach(scopedTrials) { t in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(t.test) · \(t.side)\(t.isEndurance ? " · resistência" : "")")
                                                .font(.caption.bold())
                                            Text(Fmt.dateTime.string(from: t.date))
                                                .font(.caption2).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(String(format: "%.1f kgf", t.peak))
                                            .font(.caption.bold())
                                            .monospacedDigit()
                                        Button(role: .destructive) {
                                            trialToDelete = t
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.caption)
                                                .foregroundStyle(Theme.bad)
                                                .padding(6)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Divider()
                                }
                                if let d = selectedDay {
                                    Button("Apagar toda a sessão de \(Fmt.date.string(from: d))", role: .destructive) {
                                        confirmDeleteSession = true
                                    }
                                    .font(.caption.bold())
                                    .padding(.top, 4)
                                }
                            }
                            .padding(.top, 6)
                        }
                        .font(.subheadline.bold())
                        .card()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Observações (vão no relatório)").font(.headline)
                        TextField("Conduta, orientações, plano...", text: notesBinding, axis: .vertical)
                            .lineLimit(3...8)
                            .textFieldStyle(.roundedBorder)
                    }
                    .card()

                    Button {
                        working = true
                        shareURL = ReportBuilder.makePDF(ReportData(
                            patient: patient,
                            date: selectedDay ?? sessionDays.first ?? Date(),
                            info: store.info(patient),
                            summaries: list,
                            previous: prev,
                            logo: LogoStore.shared.image,
                            endurance: enduranceList,
                            scopeLabel: isAllSessions && sessionDays.count > 1 ? "Consolidado (todas as sessões)" : nil))
                        working = false
                        showShare = shareURL != nil
                    } label: {
                        Label("Exportar relatório (PDF)", systemImage: "paperplane.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.brand)
                    .disabled(working)

                    Button {
                        shareURL = store.csvFile(for: patient)
                        showShare = true
                    } label: {
                        Label("Exportar planilha do paciente (CSV)", systemImage: "tablecells")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Resumo")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !initializedScope {
                if let latest = sessionDays.first, sessionDays.count > 1 {
                    scope = .day(latest)
                } else {
                    scope = .all
                }
                initializedScope = true
            }
        }
        .sheet(isPresented: $showShare) {
            if let url = shareURL { ActivityView(items: [url]) }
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
                if let t = trialToDelete {
                    store.deleteTrial(id: t.id)
                    if let d = selectedDay,
                       !store.sessionDays(for: patient).contains(where: { Calendar.current.isDate($0, inSameDayAs: d) }) {
                        scope = .all
                    }
                }
                trialToDelete = nil
            }
        }
        .confirmationDialog(
            selectedDay.map { "Apagar todas as medições de \(Fmt.date.string(from: $0))?" } ?? "Apagar sessão?",
            isPresented: $confirmDeleteSession,
            titleVisibility: .visible
        ) {
            Button("Apagar sessão", role: .destructive) {
                if let d = selectedDay {
                    store.deleteSession(for: patient, on: d)
                    scope = .all
                }
            }
        }
    }
}
