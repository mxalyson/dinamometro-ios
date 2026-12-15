import SwiftUI
import UIKit

/// Tudo que o relatório precisa.
struct ReportData {
    let patient: String
    let date: Date
    let info: PatientInfo
    let summaries: [TestSummary]
    let previous: (Date, [TestSummary])?
    let logo: UIImage?
    var endurance: [Trial] = []
    var scopeLabel: String? = nil

    var bodyWeight: Double? { summaries.compactMap(\.bodyWeight).first ?? info.bodyWeightValue }
    var injuredSide: String { info.injuredSide }
    var ratios: [RatioRow] { TrialStore.ratios(summaries) }
    var evolution: [EvolutionRow] {
        guard let p = previous else { return [] }
        return TrialStore.evolution(current: summaries, previous: p.1)
    }

    /// Mapa de desequilíbrio agonista/antagonista (usa as referências dos Ajustes).
    var imbalanceHighlights: [Highlight] { Imbalance.highlights(summaries) }

    var findings: [(String, Color)] {
        var out: [(String, Color)] = []
        let n = summaries.count
        let period = scopeLabel != nil ? "neste consolidado" : "nesta sessão"
        out.append(("\(n) \(n == 1 ? "teste avaliado" : "testes avaliados") \(period).", .primary))
        let flagged = summaries.filter { ($0.asymmetry ?? 0) > 10 }
            .sorted { ($0.asymmetry ?? 0) > ($1.asymmetry ?? 0) }
        if flagged.isEmpty {
            out.append(("Nenhuma assimetria acima de 10% entre os lados.", Theme.good))
        }
        for s in flagged {
            let a = s.asymmetry ?? 0
            let lado = s.weakSide == "D" ? "direito" : "esquerdo"
            let tag = a > 15 ? "assimetria relevante" : "atenção"
            var extra = ""
            if let lsi = s.lsi(injuredSide: injuredSide) {
                extra = String(format: " · LSI %.0f%%", lsi)
            }
            out.append((String(format: "%@: déficit de %.1f%% no lado %@ (%@)%@.", s.test, a, lado, tag, extra),
                        Theme.severity(a)))
        }
        let painful = summaries.compactMap { s -> String? in
            var parts: [String] = []
            if let p = s.maxPainRight, p >= 4 { parts.append("D: EVA \(p)") }
            if let p = s.maxPainLeft, p >= 4 { parts.append("E: EVA \(p)") }
            return parts.isEmpty ? nil : "\(s.test) (\(parts.joined(separator: ", ")))"
        }
        if !painful.isEmpty {
            out.append(("Dor moderada/intensa durante o teste: \(painful.joined(separator: "; ")).", Theme.warn))
        }
        for r in ratios {
            guard let ref = TrialStore.ratioReference(r.name) else { continue }
            for (lado, v) in [("direito", r.right), ("esquerdo", r.left)] {
                if let v, v < ref * 0.9 {
                    out.append((String(format: "%@ baixa no lado %@ (%.2f; referência %.2f).", r.name, lado, v, ref),
                                Theme.warn))
                }
            }
        }
        if let best = evolution.compactMap({ e -> (String, Double)? in
            let ds = [e.delta(e.prevRight, e.curRight), e.delta(e.prevLeft, e.curLeft)].compactMap { $0 }
            guard let m = ds.max() else { return nil }
            return (e.test, m)
        }).max(by: { $0.1 < $1.1 }), best.1 > 0 {
            out.append((String(format: "Maior ganho desde a avaliação anterior: %@ (+%.0f%%).", best.0, best.1),
                        Theme.brand))
        }
        return out
    }
}

// MARK: - Peças comuns

private struct ReportHeader: View {
    let data: ReportData
    let compact: Bool

    private var d: UserDefaults { .standard }

    var body: some View {
        let clinic = d.string(forKey: ProfileKeys.clinic) ?? ""
        let pro = d.string(forKey: ProfileKeys.pro) ?? "Alyson Tavares"
        let crefito = d.string(forKey: ProfileKeys.crefito) ?? ""
        let insta = d.string(forKey: ProfileKeys.insta) ?? "@alysontavaresfisio"
        let phone = d.string(forKey: ProfileKeys.phone) ?? ""
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                if let logo = data.logo {
                    Image(uiImage: logo).resizable().scaledToFit()
                        .frame(maxWidth: compact ? 90 : 140, maxHeight: compact ? 36 : 62, alignment: .leading)
                } else {
                    ZStack {
                        Circle().fill(Theme.brand)
                        Text(initials(pro)).font(.system(size: compact ? 13 : 20, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: compact ? 34 : 54, height: compact ? 34 : 54)
                }
                Spacer()
                if compact {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(data.patient).font(.system(size: 10, weight: .bold))
                        Text(data.scopeLabel ?? Fmt.date.string(from: data.date)).font(.system(size: 8)).foregroundStyle(.secondary)
                    }
                } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        if !clinic.isEmpty { Text(clinic).font(.system(size: 13, weight: .bold)) }
                        Text(pro).font(.system(size: 12, weight: clinic.isEmpty ? .bold : .regular))
                        Text(["Fisioterapeuta", crefito.isEmpty ? nil : "CREFITO \(crefito)"]
                                .compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 9)).foregroundStyle(.secondary)
                        let contact = [insta, phone].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !contact.isEmpty {
                            Text(contact).font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Rectangle().fill(Theme.brand).frame(height: compact ? 1 : 2)
        }
    }

    private func initials(_ n: String) -> String {
        n.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}

private struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.brand)
    }
}

private struct Box<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.965)))
    }
}

private struct PageShell<Content: View>: View {
    let data: ReportData
    let first: Bool
    let page: Int
    let pages: Int
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReportHeader(data: data, compact: !first)
            content
            Spacer(minLength: 0)
            HStack {
                Text("Dinamometria isométrica com célula de carga digital (~7 Hz). Valores de pico em kgf; N = kgf × 9,81.")
                Spacer()
                Text("Página \(page) de \(pages)")
            }
            .font(.system(size: 7))
            .foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(width: 595, height: 842, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
        .environment(\.colorScheme, .light)
    }
}

// MARK: - Página 1: identificação, achados, mapa e tabela

private struct CoverPage: View {
    let data: ReportData
    let pages: Int

    var body: some View {
        PageShell(data: data, first: true, page: 1, pages: pages) {
            Text("Relatório de Dinamometria Isométrica")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.brand)

            Box {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 18) {
                        info("Paciente", data.patient)
                        info("Data da avaliação", data.scopeLabel ?? Fmt.date.string(from: data.date))
                        info("Peso corporal", data.bodyWeight.map { String(format: "%.1f kg", $0) } ?? "–")
                    }
                    HStack(alignment: .top, spacing: 18) {
                        info("Idade", data.info.age.isEmpty ? "–" : "\(data.info.age) anos")
                        info("Sexo", data.info.sex.isEmpty ? "–" : data.info.sex)
                        info("Dominante", data.info.dominance.isEmpty ? "–" : data.info.dominance)
                        info("Lado acometido", data.info.injuredSide.isEmpty ? "–" : data.info.injuredSide)
                    }
                    if !data.info.diagnosis.isEmpty {
                        info("Diagnóstico / queixa", data.info.diagnosis)
                    }
                }
            }

            SectionTitle(text: "Principais achados")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(data.findings.enumerated()), id: \.offset) { _, f in
                    HStack(alignment: .top, spacing: 6) {
                        Circle().fill(f.1 == .primary ? Color.gray : f.1).frame(width: 6, height: 6).padding(.top, 4)
                        Text(f.0).font(.system(size: 10))
                    }
                }
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        BodyFigure(front: true, highlights: data.summaries.highlights)
                        BodyFigure(front: false, highlights: data.summaries.highlights)
                    }
                    .frame(height: 250)
                    HStack(spacing: 8) {
                        dot(Theme.good, "≤10%"); dot(Theme.warn, "10–15%"); dot(Theme.bad, ">15%")
                    }
                    .font(.system(size: 7))
                    Text("Cor forte = lado mais fraco").font(.system(size: 7)).foregroundStyle(.secondary)
                }
                .frame(width: 210)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.965)))

                VStack(alignment: .leading, spacing: 0) {
                    SectionTitle(text: "Resumo por teste").padding(.bottom, 6)
                    HStack(spacing: 2) {
                        Text("Teste").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Dir kgf").frame(width: 38, alignment: .trailing)
                        Text("Esq kgf").frame(width: 38, alignment: .trailing)
                        Text("Dir N/kg").frame(width: 38, alignment: .trailing)
                        Text("Esq N/kg").frame(width: 38, alignment: .trailing)
                        Text("Assim.").frame(width: 36, alignment: .trailing)
                    }
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Theme.brand)
                    .padding(.bottom, 4)
                    ForEach(data.summaries) { s in
                        HStack(spacing: 2) {
                            Text(s.test).frame(maxWidth: .infinity, alignment: .leading)
                            Text(s.right.map(Fmt.kg) ?? "–").frame(width: 38, alignment: .trailing)
                            Text(s.left.map(Fmt.kg) ?? "–").frame(width: 38, alignment: .trailing)
                            Text(s.nPerKg(s.right).map { String(format: "%.2f", $0) } ?? "–")
                                .frame(width: 38, alignment: .trailing)
                            Text(s.nPerKg(s.left).map { String(format: "%.2f", $0) } ?? "–")
                                .frame(width: 38, alignment: .trailing)
                            Text(s.asymmetry.map { String(format: "%.1f%%", $0) } ?? "–")
                                .fontWeight(.semibold)
                                .foregroundStyle(Theme.severity(s.asymmetry))
                                .frame(width: 36, alignment: .trailing)
                        }
                        .font(.system(size: 8))
                        .monospacedDigit()
                        .padding(.vertical, 3)
                        Divider()
                    }
                    Text("Melhor tentativa de cada lado. Assimetria = (1 − menor/maior) × 100.")
                        .font(.system(size: 6.5)).foregroundStyle(.secondary).padding(.top, 4)
                }
            }
        }
    }

    private func info(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.system(size: 8)).foregroundStyle(.secondary)
            Text(v).font(.system(size: 11, weight: .semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 3) { Circle().fill(c).frame(width: 6, height: 6); Text(t) }
    }
}

// MARK: - Páginas de detalhamento

private struct DetailCard: View {
    let s: TestSummary
    let injuredSide: String

    var body: some View {
        Box {
            VStack(alignment: .leading, spacing: 5) {
                AsymmetryCard(s: s, compact: true, injuredSide: injuredSide)
                CurveChart(series: [
                    s.bestRight.map { CurveChart.Series(name: "Dir", curve: $0.curve, color: Theme.brand) },
                    s.bestLeft.map { CurveChart.Series(name: "Esq", curve: $0.curve, color: Theme.leftColor) }
                ].compactMap { $0 }, compact: true)
                .frame(height: 82)
                attempts("Dir", "D")
                attempts("Esq", "E")
                if let cm = s.leverArmCm {
                    let dTq = s.torqueNm(s.right).map { String(format: "%.1f N·m", $0) } ?? "–"
                    let eTq = s.torqueNm(s.left).map { String(format: "%.1f N·m", $0) } ?? "–"
                    Text(String(format: "Torque (%.0f cm): Dir %@ · Esq %@", cm, dTq, eTq))
                        .font(.system(size: 6.5)).foregroundStyle(.secondary)
                }
                if s.maxPainRight != nil || s.maxPainLeft != nil {
                    let dP = s.maxPainRight.map { "\($0)/10" } ?? "–"
                    let eP = s.maxPainLeft.map { "\($0)/10" } ?? "–"
                    Text("Dor (EVA): Dir \(dP) · Esq \(eP)")
                        .font(.system(size: 6.5)).foregroundStyle(.secondary)
                }
                if let pos = s.position {
                    Text("Posição: \(pos)")
                        .font(.system(size: 6.5)).foregroundStyle(.secondary)
                }
                metrics("Dir", s.bestRight)
                metrics("Esq", s.bestLeft)
            }
        }
    }

    private func metrics(_ label: String, _ t: Trial?) -> some View {
        Group {
            if let m = t?.metrics {
                Text("\(label) (melhor): média \(Fmt.kg(m.meanForce)) · até o pico \(String(format: "%.1f", m.timeToPeak)) s · contração \(String(format: "%.1f", m.contractionTime)) s · impulso \(String(format: "%.0f", m.impulse)) kgf·s · fadiga \(String(format: "%.0f", m.fatigue))% · RFD* \(m.rfd.map { String(format: "%.0f", $0) } ?? "–") kgf/s")
                    .font(.system(size: 6.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func attempts(_ label: String, _ side: String) -> some View {
        let list = side == "D" ? s.rightTrials : s.leftTrials
        var txt = list.map { Fmt.kg($0.peak) }.joined(separator: " · ")
        if let m = s.mean(side), list.count > 1 { txt += String(format: "  (média %.1f", m) }
        if let cv = s.cv(side) { txt += String(format: " · CV %.1f%%)", cv) } else if list.count > 1 { txt += ")" }
        return HStack(alignment: .top, spacing: 4) {
            Text("\(label):").fontWeight(.semibold).foregroundStyle(Theme.brand)
            Text(list.isEmpty ? "–" : txt)
        }
        .font(.system(size: 7))
    }
}

private struct DetailPage: View {
    let data: ReportData
    let chunk: [TestSummary]
    let page: Int
    let pages: Int

    var body: some View {
        PageShell(data: data, first: false, page: page, pages: pages) {
            SectionTitle(text: "Detalhamento por teste")
            Text("Curvas força × tempo da melhor tentativa de cada lado e todas as tentativas registradas (kgf). * RFD estimada: a célula de carga envia ~7 leituras/s; usar apenas como orientação.")
                .font(.system(size: 8)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                      alignment: .leading, spacing: 12) {
                ForEach(chunk) { DetailCard(s: $0, injuredSide: data.injuredSide) }
            }
        }
    }
}

// MARK: - Página de resistência

private struct EndurancePage: View {
    let data: ReportData
    let chunk: [Trial]
    let page: Int
    let pages: Int

    var body: some View {
        PageShell(data: data, first: false, page: page, pages: pages) {
            SectionTitle(text: "Dinâmica e desempenho muscular (resistência)")
            Text("Repetições de contração isométrica máxima com descanso. Queda = redução do pico da 1ª para a última repetição.")
                .font(.system(size: 8)).foregroundStyle(.secondary)
            ForEach(chunk) { t in
                Box {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(t.test) · \(t.side == "D" ? "Direito" : "Esquerdo")")
                            .font(.system(size: 11, weight: .bold))
                        CurveChart(series: [.init(name: t.side, curve: t.curve, color: Theme.brand)], compact: true)
                            .frame(height: 110)
                        if let e = t.enduranceMetrics {
                            let cols: [(String, String)] = [
                                ("Data", Fmt.dateTime.string(from: t.date)),
                                ("Máximo", Fmt.kg(e.peak) + " kgf"),
                                ("Tempo contração", String(format: "%.1f s", e.contractionTime)),
                                ("Média", Fmt.kg(e.meanForce) + " kgf"),
                                ("Tempo total", String(format: "%.0f s", e.totalTime)),
                                ("Repetições", "\(e.reps.count)"),
                                ("Queda", String(format: "%.0f%%", e.drop)),
                                ("RFD*", e.rfd.map { String(format: "%.0f kgf/s", $0) } ?? "–")
                            ]
                            HStack(alignment: .top, spacing: 4) {
                                ForEach(cols.indices, id: \.self) { i in
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(cols[i].0).font(.system(size: 6.5)).foregroundStyle(Theme.brand)
                                        Text(cols[i].1).font(.system(size: 8, weight: .semibold))
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            Text("Picos por repetição: " + e.reps.map { Fmt.kg($0.peak) }.joined(separator: " → ") + " kgf")
                                .font(.system(size: 7)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Página final: razões, evolução, observações e assinatura

private struct ClosingPage: View {
    let data: ReportData
    let page: Int
    let pages: Int

    var body: some View {
        let d = UserDefaults.standard
        let pro = d.string(forKey: ProfileKeys.pro) ?? "Alyson Tavares"
        let crefito = d.string(forKey: ProfileKeys.crefito) ?? ""
        PageShell(data: data, first: false, page: page, pages: pages) {
            if !data.ratios.isEmpty {
                SectionTitle(text: "Razões agonista/antagonista")
                Box {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(spacing: 0) {
                            row(["Razão", "Direito", "Esquerdo", "Ref."], bold: true)
                            ForEach(data.ratios) { r in
                                row([r.name,
                                     r.right.map { String(format: "%.2f", $0) } ?? "–",
                                     r.left.map { String(format: "%.2f", $0) } ?? "–",
                                     TrialStore.ratioReference(r.name).map { String(format: "%.2f", $0) } ?? "–"])
                            }
                        }
                        if !data.imbalanceHighlights.isEmpty {
                            VStack(spacing: 3) {
                                HStack(spacing: 4) {
                                    BodyFigure(front: true, highlights: data.imbalanceHighlights)
                                    BodyFigure(front: false, highlights: data.imbalanceHighlights)
                                }
                                .frame(width: 150, height: 150)
                                Text("Verde = equilibrado · Vermelho = grupo relativamente fraco")
                                    .font(.system(size: 6)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Text("Razão = pico do 1º grupo ÷ pico do 2º grupo, no mesmo lado. Referências configuráveis em Ajustes; interpretar conforme o protocolo e a posição de teste usados.")
                    .font(.system(size: 7)).foregroundStyle(.secondary)
            }

            if let prev = data.previous, !data.evolution.isEmpty {
                SectionTitle(text: "Evolução desde \(Fmt.date.string(from: prev.0))")
                Box {
                    VStack(spacing: 0) {
                        row(["Teste", "Dir antes → agora", "Δ Dir", "Esq antes → agora", "Δ Esq"], bold: true)
                        ForEach(data.evolution) { e in
                            row([e.test,
                                 pair(e.prevRight, e.curRight), pct(e.delta(e.prevRight, e.curRight)),
                                 pair(e.prevLeft, e.curLeft), pct(e.delta(e.prevLeft, e.curLeft))])
                        }
                    }
                }
            }

            SectionTitle(text: "Observações")
            Box {
                Text(data.info.notes.isEmpty ? " \n \n " : data.info.notes)
                    .font(.system(size: 10))
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
            }

            SectionTitle(text: "Como ler este relatório")
            VStack(alignment: .leading, spacing: 3) {
                Text("• Pico: maior força registrada em cada contração isométrica máxima (kgf).")
                Text("• N/kg e Torque (N·m): força normalizada pelo peso corporal e torque (F × braço de alavanca), para comparar sessões.")
                Text("• Assimetria e LSI: diferença entre os lados (verde ≤10%, amarelo 10–15%, vermelho >15%). LSI = acometido ÷ não acometido × 100%.")
                Text("• CV e EVA: CV indica consistência entre tentativas; EVA (0–10) registra a dor relatada durante o teste.")
            }
            .font(.system(size: 8))
            .foregroundStyle(.secondary)

            Spacer(minLength: 30)
            VStack(spacing: 3) {
                Rectangle().fill(Color.black.opacity(0.6)).frame(width: 220, height: 0.8)
                Text(pro).font(.system(size: 10, weight: .semibold))
                Text(["Fisioterapeuta", crefito.isEmpty ? nil : "CREFITO \(crefito)"]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 8)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func row(_ cols: [String], bold: Bool = false) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(cols.enumerated()), id: \.offset) { i, c in
                Text(c).frame(maxWidth: .infinity, alignment: i == 0 ? .leading : .trailing)
            }
        }
        .font(.system(size: 8, weight: bold ? .bold : .regular))
        .foregroundStyle(bold ? Theme.brand : .primary)
        .monospacedDigit()
        .padding(.vertical, 3)
    }

    private func pair(_ a: Double?, _ b: Double?) -> String {
        "\(a.map(Fmt.kg) ?? "–") → \(b.map(Fmt.kg) ?? "–")"
    }

    private func pct(_ v: Double?) -> String {
        guard let v else { return "–" }
        return String(format: "%+.0f%%", v)
    }
}

// MARK: - Geração do PDF

enum ReportBuilder {
    @MainActor
    static func makePDF(_ data: ReportData, to dest: URL? = nil, pngDir: URL? = nil) -> URL? {
        let perPage = 4
        var chunks: [[TestSummary]] = []
        var rest = data.summaries
        while !rest.isEmpty {
            chunks.append(Array(rest.prefix(perPage)))
            rest = Array(rest.dropFirst(perPage))
        }
        var eChunks: [[Trial]] = []
        var eRest = data.endurance
        while !eRest.isEmpty {
            eChunks.append(Array(eRest.prefix(3)))
            eRest = Array(eRest.dropFirst(3))
        }
        let pages = 1 + chunks.count + eChunks.count + 1

        let safe = data.patient.replacingOccurrences(of: " ", with: "_")
        let url = dest ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("Relatorio_\(safe).pdf")

        var views: [AnyView] = [AnyView(CoverPage(data: data, pages: pages))]
        for (i, c) in chunks.enumerated() {
            views.append(AnyView(DetailPage(data: data, chunk: c, page: i + 2, pages: pages)))
        }
        for (i, c) in eChunks.enumerated() {
            views.append(AnyView(EndurancePage(data: data, chunk: c, page: 2 + chunks.count + i, pages: pages)))
        }
        views.append(AnyView(ClosingPage(data: data, page: pages, pages: pages)))

        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        for v in views {
            let r = ImageRenderer(content: v.frame(width: 595, height: 842))
            r.proposedSize = ProposedViewSize(width: 595, height: 842)
            r.render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
        if let pngDir {
            for (i, v) in views.enumerated() {
                let r = ImageRenderer(content: v.frame(width: 595, height: 842))
                r.scale = 2
                if let d = r.uiImage?.pngData() {
                    try? d.write(to: pngDir.appendingPathComponent("relatorio_p\(i + 1).png"))
                }
            }
        }
        return url
    }
}
