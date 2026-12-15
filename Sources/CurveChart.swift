import SwiftUI
import Charts

struct CurvePoint: Identifiable {
    let id = UUID()
    let t: Double
    let kg: Double
    let series: String
}

/// Curva força × tempo de uma ou mais tentativas.
struct CurveChart: View {
    struct Series {
        let name: String
        let curve: [[Double]]
        let color: Color
    }
    let series: [Series]
    var duration: Double? = nil
    var peak: Double? = nil
    var compact = false

    private var points: [CurvePoint] {
        series.flatMap { s in
            s.curve.compactMap { p in p.count >= 2 ? CurvePoint(t: p[0], kg: p[1], series: s.name) : nil }
        }
    }

    var body: some View {
        let pts = points
        let maxT = max(duration ?? 0, pts.map(\.t).max() ?? 1, 1)
        let maxY = max(5, (pts.map(\.kg).max() ?? 0) * 1.2, (peak ?? 0) * 1.2)
        Chart {
            ForEach(pts) { p in
                LineMark(x: .value("Tempo (s)", p.t), y: .value("kgf", p.kg),
                         series: .value("Lado", p.series))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(by: .value("Lado", p.series))
                    .lineStyle(StrokeStyle(lineWidth: compact ? 1.5 : 2.5))
            }
            if let peak, peak > 0 {
                RuleMark(y: .value("Pico", peak))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Theme.bad)
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Pico \(Fmt.kg(peak)) kgf")
                            .font(compact ? .system(size: 7) : .caption2.bold())
                            .foregroundStyle(Theme.bad)
                    }
            }
        }
        .chartForegroundStyleScale(domain: series.map(\.name), range: series.map(\.color))
        .chartXScale(domain: 0...maxT)
        .chartYScale(domain: 0...maxY)
        .chartXAxisLabel(compact ? "" : "segundos", alignment: .trailing)
        .chartLegend(series.count > 1 && !compact ? .visible : .hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: compact ? 3 : 5)) { _ in
                AxisGridLine()
                AxisValueLabel().font(.system(size: compact ? 6 : 10))
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: compact ? 3 : 4)) { _ in
                AxisGridLine()
                AxisValueLabel().font(.system(size: compact ? 6 : 10))
            }
        }
        .overlay(alignment: .topLeading) {
            if compact && series.count > 1 {
                HStack(spacing: 8) {
                    ForEach(series, id: \.name) { s in
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 1).fill(s.color).frame(width: 10, height: 2)
                            Text(s.name).font(.system(size: 6))
                        }
                    }
                }
                .padding(2)
                .background(Color.white.opacity(0.8))
            }
        }
    }
}
