import SwiftUI

/// Regiões musculares desenhadas no boneco (desenho próprio, simplificado).
enum Region: CaseIterable {
    case deltoid, shoulderFront, shoulderBack, forearm
    case hipFlexor, adductor, quadriceps
    case gluteMax, gluteMed, hamstrings, calf

    var isFront: Bool {
        switch self {
        case .deltoid, .shoulderFront, .forearm, .hipFlexor, .adductor, .quadriceps: return true
        default: return false
        }
    }

    /// Retângulo no lado ESQUERDO da tela, em coordenadas 200×420.
    var rect: CGRect {
        switch self {
        case .deltoid:       return CGRect(x: 40, y: 68, width: 26, height: 30)
        case .shoulderFront: return CGRect(x: 66, y: 76, width: 30, height: 26)
        case .shoulderBack:  return CGRect(x: 66, y: 78, width: 30, height: 34)
        case .forearm:       return CGRect(x: 34, y: 158, width: 20, height: 60)
        case .hipFlexor:     return CGRect(x: 70, y: 204, width: 26, height: 30)
        case .adductor:      return CGRect(x: 86, y: 228, width: 12, height: 70)
        case .quadriceps:    return CGRect(x: 69, y: 234, width: 28, height: 84)
        case .gluteMax:      return CGRect(x: 68, y: 198, width: 32, height: 40)
        case .gluteMed:      return CGRect(x: 63, y: 186, width: 24, height: 22)
        case .hamstrings:    return CGRect(x: 69, y: 242, width: 28, height: 78)
        case .calf:          return CGRect(x: 70, y: 330, width: 26, height: 50)
        }
    }

    var isEllipse: Bool {
        switch self {
        case .forearm, .adductor, .quadriceps, .hamstrings: return false
        default: return true
        }
    }

    static func forTest(_ test: String) -> Region? {
        switch test {
        case "Abdução quadril": return .gluteMed
        case "Adução quadril": return .adductor
        case "Extensão quadril", "RE quadril": return .gluteMax
        case "Flexão quadril", "RI quadril": return .hipFlexor
        case "Extensão joelho": return .quadriceps
        case "Flexão joelho": return .hamstrings
        case "RE ombro": return .shoulderBack
        case "RI ombro": return .shoulderFront
        case "Abdução ombro": return .deltoid
        case "Flexão plantar": return .calf
        case "Preensão palmar": return .forearm
        default: return nil
        }
    }
}

struct Highlight {
    let region: Region
    let side: String   // "D" ou "E" (lado do paciente)
    let color: Color
    let strong: Bool   // lado mais fraco em destaque
}

extension Array where Element == TestSummary {
    var highlights: [Highlight] {
        var out: [Highlight] = []
        for s in self {
            guard let r = Region.forTest(s.test) else { continue }
            let c = Theme.severity(s.asymmetry)
            for side in ["D", "E"] {
                let has = side == "D" ? s.right != nil : s.left != nil
                guard has else { continue }
                let weak = s.weakSide == nil || s.weakSide == side
                out.append(Highlight(region: r, side: side, color: c, strong: weak))
            }
        }
        return out
    }
}

/// Um boneco (frente ou costas) com as regiões testadas coloridas.
struct BodyFigure: View {
    let front: Bool
    let highlights: [Highlight]

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 200, size.height / 420)
            let ox = (size.width - 200 * s) / 2
            let oy = (size.height - 420 * s) / 2
            func tr(_ r: CGRect) -> CGRect {
                CGRect(x: ox + r.minX * s, y: oy + r.minY * s, width: r.width * s, height: r.height * s)
            }
            func mirror(_ r: CGRect) -> CGRect {
                CGRect(x: 200 - r.maxX, y: r.minY, width: r.width, height: r.height)
            }

            // Silhueta base
            let base: [(CGRect, CGFloat)] = [
                (CGRect(x: 82, y: 12, width: 36, height: 44), 18),   // cabeça
                (CGRect(x: 91, y: 52, width: 18, height: 18), 4),    // pescoço
                (CGRect(x: 62, y: 66, width: 76, height: 132), 20),  // tronco
                (CGRect(x: 66, y: 186, width: 68, height: 46), 16),  // pelve
                (CGRect(x: 38, y: 72, width: 22, height: 84), 11),   // braço
                (CGRect(x: 34, y: 152, width: 20, height: 74), 10),  // antebraço
                (CGRect(x: 32, y: 224, width: 22, height: 26), 11),  // mão
                (CGRect(x: 68, y: 222, width: 31, height: 102), 15), // coxa
                (CGRect(x: 71, y: 322, width: 26, height: 80), 12),  // perna
                (CGRect(x: 66, y: 398, width: 31, height: 14), 7)    // pé
            ]
            for (r, rad) in base {
                for rr in (r.midX == 100 ? [r] : [r, mirror(r)]) {
                    let p = Path(roundedRect: tr(rr), cornerRadius: rad * s)
                    ctx.fill(p, with: .color(Theme.figure))
                    ctx.stroke(p, with: .color(Theme.figureLine), lineWidth: 0.8)
                }
            }
            // Linha central (dá leitura de frente/costas)
            var mid = Path()
            mid.move(to: CGPoint(x: ox + 100 * s, y: oy + (front ? 84 : 70) * s))
            mid.addLine(to: CGPoint(x: ox + 100 * s, y: oy + (front ? 180 : 196) * s))
            ctx.stroke(mid, with: .color(Theme.figureLine), lineWidth: 1)

            // Regiões testadas
            for h in highlights where h.region.isFront == front {
                // Frente: lado direito do paciente fica à esquerda da tela. Costas: o contrário.
                let onScreenLeft = front ? (h.side == "D") : (h.side == "E")
                let r = onScreenLeft ? h.region.rect : mirror(h.region.rect)
                let p = h.region.isEllipse
                    ? Path(ellipseIn: tr(r))
                    : Path(roundedRect: tr(r), cornerRadius: 8 * s)
                ctx.fill(p, with: .color(h.color.opacity(h.strong ? 0.95 : 0.45)))
            }
        }
        .overlay(alignment: .bottom) {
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
