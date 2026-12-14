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
                        AsymmetryCard(s: s).card()
                    }

                    Button {
                        working = true
                        shareURL = ReportBuilder.makePDF(patient: patient, date: date ?? Date(), summaries: list)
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
