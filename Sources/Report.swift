import SwiftUI
import UIKit

/// Página A4 (595×842 pt) do relatório.
struct ReportPage: View {
    let patient: String
    let date: Date
    let bodyWeight: Double?
    let summaries: [TestSummary]   // testes desta página
    let all: [TestSummary]         // todos (para o mapa)
    let first: Bool
    let page: Int
    let pages: Int
    let logo: UIImage?

    private var d: UserDefaults { .standard }
    private var clinic: String { d.string(forKey: ProfileKeys.clinic) ?? "" }
    private var pro: String { d.string(forKey: ProfileKeys.pro) ?? "Alyson Tavares" }
    private var crefito: String { d.string(forKey: ProfileKeys.crefito) ?? "" }
    private var insta: String { d.string(forKey: ProfileKeys.insta) ?? "@alysontavaresfisio" }
    private var phone: String { d.string(forKey: ProfileKeys.phone) ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Rectangle().fill(Theme.brand).frame(height: 2)

            if first {
                Text("Relatório de Dinamometria Isométrica")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.brand)
                patientBlock
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            BodyFigure(front: true, highlights: all.highlights)
                            BodyFigure(front: false, highlights: all.highlights)
                        }
                        .frame(height: 230)
                        legend
                    }
                    .frame(width: 230)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.97)))
                    tableBlock
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                      spacing: 12) {
                ForEach(summaries) { s in
                    AsymmetryCard(s: s, compact: true)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.97)))
                }
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(36)
        .frame(width: 595, height: 842, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            if let logo {
                Image(uiImage: logo).resizable().scaledToFit()
                    .frame(maxWidth: 130, maxHeight: 60, alignment: .leading)
            } else {
                ZStack {
                    Circle().fill(Theme.brand)
                    Text(initials(pro)).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: 52, height: 52)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if !clinic.isEmpty { Text(clinic).font(.system(size: 13, weight: .bold)) }
                Text(pro).font(.system(size: 12, weight: clinic.isEmpty ? .bold : .regular))
                Text(["Fisioterapeuta", crefito.isEmpty ? nil : "CREFITO \(crefito)"]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                let contact = [insta, phone].filter { !$0.isEmpty }.joined(separator: " · ")
                if !contact.isEmpty {
                    Text(contact).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var patientBlock: some View {
        HStack(spacing: 24) {
            info("Paciente", patient)
            info("Data", Fmt.date.string(from: date))
            info("Peso corporal", bodyWeight.map { String(format: "%.1f kg", $0) } ?? "–")
        }
    }

    private func info(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.system(size: 9)).foregroundStyle(.secondary)
            Text(v).font(.system(size: 12, weight: .semibold))
        }
    }

    private var legend: some View {
        HStack(spacing: 8) {
            dot(Theme.good, "≤10%"); dot(Theme.warn, "10–15%"); dot(Theme.bad, ">15%")
        }
        .font(.system(size: 8))
    }

    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 3) { Circle().fill(c).frame(width: 6, height: 6); Text(t) }
    }

    /// Tabela-resumo ao lado do mapa.
    private var tableBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Teste").frame(maxWidth: .infinity, alignment: .leading)
                Text("Dir").frame(width: 40, alignment: .trailing)
                Text("Esq").frame(width: 40, alignment: .trailing)
                Text("Assim.").frame(width: 44, alignment: .trailing)
            }
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(Theme.brand)
            .padding(.bottom, 4)
            ForEach(all) { s in
                HStack {
                    Text(s.test).frame(maxWidth: .infinity, alignment: .leading)
                    Text(s.right.map(Fmt.kg) ?? "–").frame(width: 40, alignment: .trailing)
                    Text(s.left.map(Fmt.kg) ?? "–").frame(width: 40, alignment: .trailing)
                    Text(s.asymmetry.map { String(format: "%.1f%%", $0) } ?? "–")
                        .foregroundStyle(Theme.severity(s.asymmetry))
                        .frame(width: 44, alignment: .trailing)
                }
                .font(.system(size: 9))
                .monospacedDigit()
                .padding(.vertical, 3)
                Divider()
            }
            Text("Valores em kgf (melhor tentativa de cada lado).")
                .font(.system(size: 7)).foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    private var footer: some View {
        HStack {
            Text("Pico de força isométrica medido com dinamômetro digital. Assimetria = (1 − menor/maior) × 100.")
            Spacer()
            Text("Página \(page) de \(pages)")
        }
        .font(.system(size: 7))
        .foregroundStyle(.secondary)
    }

    private func initials(_ n: String) -> String {
        n.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

enum ReportBuilder {
    /// Gera o PDF e devolve o arquivo temporário.
    @MainActor
    static func makePDF(patient: String, date: Date, summaries: [TestSummary],
                        to dest: URL? = nil) -> URL? {
        let firstCount = 4, perPage = 12
        var chunks: [[TestSummary]] = [Array(summaries.prefix(firstCount))]
        var rest = Array(summaries.dropFirst(firstCount))
        while !rest.isEmpty {
            chunks.append(Array(rest.prefix(perPage)))
            rest = Array(rest.dropFirst(perPage))
        }
        let bw = summaries.compactMap(\.bodyWeight).first
        let safe = patient.replacingOccurrences(of: " ", with: "_")
        let url = dest ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("Relatorio_\(safe).pdf")

        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        for (i, chunk) in chunks.enumerated() {
            let page = ReportPage(patient: patient, date: date, bodyWeight: bw,
                                  summaries: chunk, all: summaries, first: i == 0,
                                  page: i + 1, pages: chunks.count, logo: LogoStore.shared.image)
            let r = ImageRenderer(content: page)
            r.proposedSize = ProposedViewSize(width: 595, height: 842)
            r.render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
        return url
    }
}
