import Foundation

/// Métricas de uma contração (ou de uma repetição).
struct TrialMetrics {
    let peak: Double            // kgf
    let timeToPeak: Double      // s, do início (10% do pico) até o pico
    let meanForce: Double       // kgf, média enquanto ≥ 50% do pico
    let contractionTime: Double // s, tempo com força ≥ 50% do pico
    let impulse: Double         // kgf·s, área sob a curva nesse intervalo
    let fatigue: Double         // %, queda do pico até o último 1 s da contração
    let rfd: Double?            // kgf/s, ESTIMATIVA (20%→80% do pico)
}

struct Rep {
    let start: Double
    let end: Double
    let peak: Double
    let mean: Double
    var duration: Double { end - start }
}

/// Resultado de um teste de resistência (várias repetições).
struct EnduranceMetrics {
    let reps: [Rep]
    let peak: Double
    let meanForce: Double
    let contractionTime: Double
    let totalTime: Double
    let drop: Double      // %, queda do pico da 1ª para a última repetição
    let rfd: Double?
}

enum Metrics {
    private static func clean(_ c: [[Double]]) -> [(t: Double, f: Double)] {
        c.compactMap { $0.count >= 2 ? (t: $0[0], f: $0[1]) : nil }
    }

    /// Área sob a curva (trapézios).
    private static func area(_ p: ArraySlice<(t: Double, f: Double)>) -> Double {
        var a = 0.0
        var prev: (t: Double, f: Double)?
        for x in p {
            if let q = prev { a += (x.t - q.t) * (x.f + q.f) / 2 }
            prev = x
        }
        return a
    }

    /// Instante em que a curva cruza `level` subindo, antes do índice `upTo`.
    private static func crossing(_ p: [(t: Double, f: Double)], _ level: Double, upTo: Int) -> Double? {
        guard upTo > 0 else { return nil }
        for j in 1...upTo where p[j - 1].f < level && p[j].f >= level {
            let df = p[j].f - p[j - 1].f
            let frac = df > 0 ? (level - p[j - 1].f) / df : 0
            return p[j - 1].t + frac * (p[j].t - p[j - 1].t)
        }
        return nil
    }

    static func compute(_ curve: [[Double]]) -> TrialMetrics? {
        compute(points: clean(curve))
    }

    private static func compute(points p: [(t: Double, f: Double)]) -> TrialMetrics? {
        guard p.count >= 3,
              let iPeak = p.indices.max(by: { p[$0].f < p[$1].f }) else { return nil }
        let peak = p[iPeak].f
        guard peak > 0.5 else { return nil }

        let half = 0.5 * peak
        guard let first = p.firstIndex(where: { $0.f >= half }),
              let last = p.lastIndex(where: { $0.f >= half }), last > first else {
            return TrialMetrics(peak: peak, timeToPeak: 0, meanForce: peak, contractionTime: 0,
                                impulse: 0, fatigue: 0, rfd: nil)
        }
        let win = p[first...last]
        let dur = p[last].t - p[first].t
        let imp = area(win)
        let mean = dur > 0 ? imp / dur : peak

        let onset = crossing(p, 0.1 * peak, upTo: iPeak) ?? p[0].t
        let ttp = max(0, p[iPeak].t - onset)

        let tailStart = p[last].t - 1
        let tail = win.filter { $0.t >= tailStart }.map { $0.f }
        let tailMean = tail.isEmpty ? peak : tail.reduce(0, +) / Double(tail.count)
        let fatigue = max(0, (peak - tailMean) / peak * 100)

        var rfd: Double?
        if let t20 = crossing(p, 0.2 * peak, upTo: iPeak),
           let t80 = crossing(p, 0.8 * peak, upTo: iPeak), t80 > t20 {
            rfd = 0.6 * peak / (t80 - t20)
        }
        return TrialMetrics(peak: peak, timeToPeak: ttp, meanForce: mean, contractionTime: dur,
                            impulse: imp, fatigue: fatigue, rfd: rfd)
    }

    /// Separa as repetições (força ≥ 30% do pico geral) e calcula o resumo.
    static func endurance(_ curve: [[Double]]) -> EnduranceMetrics? {
        let p = clean(curve)
        guard let peak = p.map { $0.f }.max(), peak > 0.5, let lastT = p.last?.t else { return nil }
        let thr = 0.3 * peak

        var segs: [(Int, Int)] = []
        var start: Int?
        for (i, x) in p.enumerated() {
            if x.f >= thr, start == nil { start = i }
            if x.f < thr, let s = start { segs.append((s, i - 1)); start = nil }
        }
        if let s = start { segs.append((s, p.count - 1)) }

        // junta pausas curtas (< 0,4 s) e descarta trechos < 0,5 s
        var merged: [(Int, Int)] = []
        for s in segs {
            if let l = merged.last, p[s.0].t - p[l.1].t < 0.4 {
                merged[merged.count - 1] = (l.0, s.1)
            } else {
                merged.append(s)
            }
        }
        let reps: [Rep] = merged.compactMap { a, b in
            guard b > a, p[b].t - p[a].t >= 0.5 else { return nil }
            let w = p[a...b]
            let d = p[b].t - p[a].t
            return Rep(start: p[a].t, end: p[b].t, peak: w.map { $0.f }.max() ?? 0, mean: area(w) / d)
        }
        guard !reps.isEmpty else { return nil }

        let contraction = reps.map { $0.duration }.reduce(0, +)
        let mean = reps.map { $0.mean * $0.duration }.reduce(0, +) / max(contraction, 0.001)
        let drop = reps.count >= 2 ? max(0, (reps[0].peak - reps[reps.count - 1].peak) / reps[0].peak * 100) : 0

        // RFD da 1ª repetição
        let firstRep = p.filter { $0.t <= reps[0].end + 0.01 }
        let rfd = compute(points: firstRep)?.rfd

        return EnduranceMetrics(reps: reps, peak: peak, meanForce: mean, contractionTime: contraction,
                                totalTime: lastT, drop: drop, rfd: rfd)
    }
}

extension Trial {
    var metrics: TrialMetrics? { Metrics.compute(curve) }
    var enduranceMetrics: EnduranceMetrics? { Metrics.endurance(curve) }
}
