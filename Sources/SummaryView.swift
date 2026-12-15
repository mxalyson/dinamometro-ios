import SwiftUI

/// Barras Esq/Dir de um teste, no estilo "Assimetria de ...".
struct AsymmetryCard: View {
    let s: TestSummary
    var compact = false

    var body: some View {
        let maxV = max(s.left ?? 0, s.right ?? 0, 0.1)
        let col = Theme.severity(s.asymmetry)
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.test)
                    .font(compact ? .system(size: 11, weight: .semibold) : .headline)
                Spacer()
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
                if let n = s.nPerKg(v) {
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
    @ObservedObject var store: TrialStore
    let patient: String
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var working = false

    private var notesBinding: Binding<String> {
        Binding(get: { store.info(patient).notes },
                set: { v in var i = store.info(patient); i.notes = v; store.setInfo(patient, i) })
    }

    private func pct(_ v: Double?) -> String {
        guard let v else { return "–" }
        return String(format: "%+.0f%%", v)
    }

    var body: some View {
        let list = store.summaries(for: patient)
        let date = store.lastSessionDate(for: patient)
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(patient).font(.title2.bold())
                    if let date {
                        Text("Sessão de \(Fmt.date.string(from: date))")
                            .foregroundStyle(.secondary)
                    }
                }
                .card()

                if list.isEmpty {
                    Text("Grave tentativas dos dois lados para ver o resumo.")
                        .foregroundStyle(.secondary)
                        .card()
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Mapa dos testes").font(.headline)
                        BodyMapView(summaries: list)
                    }
                    .card()

                    ForEach(list) { s in
                        VStack(alignment: .leading, spacing: 10) {
                            AsymmetryCard(s: s)
                            CurveChart(series: [
                                s.bestRight.map { CurveChart.Series(name: "Dir", curve: $0.curve, color: Theme.brand) },
                                s.bestLeft.map { CurveChart.Series(name: "Esq", curve: $0.curve, color: Theme.leftColor) }
                            ].compactMap { $0 })
                            .frame(height: 140)
                            ForEach([("Dir", s.bestRight), ("Esq", s.bestLeft)], id: \.0) { item in
                                if let m = item.1?.metrics {
                                    Text("\(item.0): média \(Fmt.kg(m.meanForce)) kgf · até o pico \(String(format: "%.1f", m.timeToPeak)) s · contração \(String(format: "%.1f", m.contractionTime)) s · fadiga \(String(format: "%.0f", m.fatigue))% · RFD* \(m.rfd.map { String(format: "%.0f", $0) } ?? "–") kgf/s")
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .card()
                    }

                    ForEach(store.endurance(for: patient)) { t in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(t.test) · \(t.side) · resistência").font(.headline)
                            CurveChart(series: [.init(name: t.side, curve: t.curve, color: Theme.brand)])
                                .frame(height: 140)
                            if let e = t.enduranceMetrics {
                                Text(String(format: "%d repetições · máx %.1f kgf · média %.1f kgf · queda %.0f%% · total %.0f s",
                                            e.reps.count, e.peak, e.meanForce, e.drop, e.totalTime))
                                    .font(.caption).foregroundStyle(.secondary)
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

                    if let prev = store.previousSummaries(for: patient) {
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
                            patient: patient, date: date ?? Date(), info: store.info(patient),
                            summaries: list, previous: store.previousSummaries(for: patient),
                            logo: LogoStore.shared.image,
                            endurance: store.endurance(for: patient)))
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
                        shareURL = store.csvFile()
                        showShare = true
                    } label: {
                        Label("Exportar planilha (CSV)", systemImage: "tablecells")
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
        .sheet(isPresented: $showShare) {
            if let url = shareURL { ActivityView(items: [url]) }
        }
    }
}
