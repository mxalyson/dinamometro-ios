import SwiftUI
import CoreGraphics

/// Músculos (nomes do mapa em MuscleData) usados por cada teste.
enum TestMuscles {
    static func forTest(_ test: String) -> Set<String> {
        switch test {
        case "Abdução quadril", "RI quadril": return ["GLUTE_MED"]
        case "Adução quadril": return ["ABDUCTORS", "ABDUCTOR"]
        case "Extensão quadril", "RE quadril": return ["GLUTEAL"]
        case "Flexão quadril": return ["RECTUS"]
        case "Extensão joelho": return ["QUADRICEPS", "RECTUS"]
        case "Flexão joelho": return ["HAMSTRING"]
        case "RE ombro": return ["BACK_DELTOIDS"]
        case "RI ombro": return ["CHEST"]
        case "Abdução ombro": return ["FRONT_DELTOIDS"]
        case "Flexão plantar": return ["CALVES", "LEFT_SOLEUS", "RIGHT_SOLEUS"]
        case "Preensão palmar": return ["FOREARM"]
        default: return []
        }
    }

    static let handsFeetFront: [[CGPoint]] = [
        [CGPoint(x: -0.5, y: 99.5), CGPoint(x: 5.5, y: 101.5), CGPoint(x: 6.5, y: 108), CGPoint(x: 4, y: 113),
         CGPoint(x: 0.5, y: 112.5), CGPoint(x: -2, y: 106)],
        [CGPoint(x: 23, y: 194.5), CGPoint(x: 35, y: 194.5), CGPoint(x: 36.5, y: 200.5), CGPoint(x: 33, y: 205),
         CGPoint(x: 24, y: 205), CGPoint(x: 21.5, y: 200.5)]
    ]
    static let handsFeetBack: [[CGPoint]] = [
        [CGPoint(x: -0.5, y: 105), CGPoint(x: 5.5, y: 108.5), CGPoint(x: 6.5, y: 115), CGPoint(x: 4, y: 120),
         CGPoint(x: 0.5, y: 119.5), CGPoint(x: -2, y: 113)],
        [CGPoint(x: 25, y: 202), CGPoint(x: 35, y: 202), CGPoint(x: 36.5, y: 207), CGPoint(x: 34, y: 210),
         CGPoint(x: 26, y: 210), CGPoint(x: 23.5, y: 207)]
    ]

    /// Glúteo médio: região súpero-lateral do glúteo (vista posterior, lado esquerdo da tela).
    static let gluteMed: [CGPoint] = [
        CGPoint(x: 30.0, y: 100.0), CGPoint(x: 37.5, y: 97.5), CGPoint(x: 44.0, y: 100.5),
        CGPoint(x: 37.0, y: 106.0), CGPoint(x: 30.5, y: 108.5)
    ]
}

struct Highlight {
    let muscles: Set<String>
    let side: String   // "D" ou "E" (lado do paciente)
    let color: Color
    let strong: Bool   // lado mais fraco em destaque
}

extension Array where Element == TestSummary {
    var highlights: [Highlight] {
        var out: [Highlight] = []
        for s in self {
            let m = TestMuscles.forTest(s.test)
            guard !m.isEmpty else { continue }
            let c = Theme.severity(s.asymmetry)
            for side in ["D", "E"] {
                let has = side == "D" ? s.right != nil : s.left != nil
                guard has else { continue }
                let weak = s.weakSide == nil || s.weakSide == side
                out.append(Highlight(muscles: m, side: side, color: c, strong: weak))
            }
        }
        // Os mais graves por último (desenhados por cima)
        func rank(_ h: Highlight) -> Int { (h.strong ? 10 : 0) }
        return out.sorted { rank($0) < rank($1) }
    }
}

/// Figura anatômica (frente ou costas) com os músculos testados coloridos.
struct BodyFigure: View {
    let front: Bool
    let highlights: [Highlight]

    var body: some View {
        VStack(spacing: 4) {
            Canvas { ctx, size in
                // Área de desenho: x de -4 a 104, y de 0 a 212 (inclui mãos e pés)
                let vw: CGFloat = 108, vh: CGFloat = 212
                let s = min(size.width / vw, size.height / vh)
                let ox = (size.width - vw * s) / 2 + 4 * s
                let oy = (size.height - vh * s) / 2
                func path(_ pts: [CGPoint], mirror: Bool = false) -> Path {
                    var p = Path()
                    let mapped = pts.map { pt in
                        CGPoint(x: ox + (mirror ? 100 - pt.x : pt.x) * s, y: oy + pt.y * s)
                    }
                    p.addLines(mapped)
                    p.closeSubpath()
                    return p
                }
                // Frente: lado direito do paciente fica à esquerda da tela. Costas: o contrário.
                func screenLeft(_ side: String) -> Bool { front ? side == "D" : side == "E" }

                // Mãos e pés (iguais nas duas vistas)
                for mirror in [false, true] {
                    for part in (front ? TestMuscles.handsFeetFront : TestMuscles.handsFeetBack) {
                        let p = path(part, mirror: mirror)
                        ctx.fill(p, with: .color(Theme.figure))
                        ctx.stroke(p, with: .color(.white), lineWidth: max(0.6, 0.35 * s))
                    }
                }
                // Corta o tendão que passa do tornozelo na vista de costas
                ctx.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: oy + 202 * s)))

                let polys = front ? MuscleData.front : MuscleData.back
                for m in polys {
                    let p = path(m.pts)
                    ctx.fill(p, with: .color(Theme.figure))
                    ctx.stroke(p, with: .color(.white), lineWidth: max(0.6, 0.35 * s))
                }
                for h in highlights {
                    let c = h.color.opacity(h.strong ? 0.95 : 0.45)
                    for m in polys where h.muscles.contains(m.muscle) && m.screenLeft == screenLeft(h.side) {
                        let p = path(m.pts)
                        ctx.fill(p, with: .color(c))
                        ctx.stroke(p, with: .color(.white), lineWidth: max(0.6, 0.35 * s))
                    }
                    if !front && h.muscles.contains("GLUTE_MED") {
                        let p = path(TestMuscles.gluteMed, mirror: !screenLeft(h.side))
                        ctx.fill(p, with: .color(c))
                        ctx.stroke(p, with: .color(.white), lineWidth: max(0.6, 0.35 * s))
                    }
                }
            }
            HStack {
                Text(front ? "D" : "E")
                Spacer()
                Text(front ? "Frente" : "Costas").fontWeight(.semibold)
                Spacer()
                Text(front ? "E" : "D")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

struct BodyMapView: View {
    let summaries: [TestSummary]

    var body: some View {
        let hl = summaries.highlights
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                BodyFigure(front: true, highlights: hl)
                BodyFigure(front: false, highlights: hl)
            }
            .frame(height: 260)
            HStack(spacing: 12) {
                legend(Theme.good, "≤10%")
                legend(Theme.warn, "10–15%")
                legend(Theme.bad, ">15%")
                legend(Theme.brand, "1 lado")
            }
            .font(.caption2)
            Text("Cor forte = lado mais fraco")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 8, height: 8)
            Text(t).foregroundStyle(.secondary)
        }
    }
}

/// Colore agonista/antagonista conforme a razão e a referência dos Ajustes.
enum Imbalance {
    static func highlights(_ list: [TestSummary]) -> [Highlight] {
        var out: [Highlight] = []
        for (name, num, den) in TrialStore.ratioPairs {
            guard let ref = TrialStore.ratioReference(name),
                  let n = list.first(where: { $0.test == num }),
                  let d = list.first(where: { $0.test == den }) else { continue }
            for side in ["D", "E"] {
                let nv = side == "D" ? n.right : n.left
                let dv = side == "D" ? d.right : d.left
                guard let nv, let dv, dv > 0 else { continue }
                let r = nv / dv
                let numColor: Color, denColor: Color
                if r < ref * 0.9 { numColor = Theme.bad; denColor = Theme.good }
                else if r > ref * 1.1 { numColor = Theme.good; denColor = Theme.bad }
                else { numColor = Theme.good; denColor = Theme.good }
                out.append(Highlight(muscles: TestMuscles.forTest(num), side: side, color: numColor, strong: true))
                out.append(Highlight(muscles: TestMuscles.forTest(den), side: side, color: denColor, strong: true))
            }
        }
        return out
    }
}
