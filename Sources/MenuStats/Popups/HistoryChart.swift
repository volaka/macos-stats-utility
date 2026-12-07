import Charts
import MenuStatsCore
import SwiftUI

/// Area + line history graph with gridlines, optional legend and a hover readout. The curves are
/// monotone, so they never overshoot the data (and never dip below zero).
struct HistoryChart: View {
    struct Series: Identifiable {
        let name: String
        let values: [Double]
        let color: Color
        var id: String { name }
    }

    let series: [Series]
    let maxValue: Double?
    let format: (Double) -> String
    let interval: Double

    @State private var hoverIndex: Int?

    private var count: Int { series.map(\.values.count).max() ?? 0 }
    private var lastIndex: Int { max(count - 1, 0) }

    private var yMax: Double {
        maxValue ?? max(series.flatMap(\.values).max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            chart
            if series.count > 1 { legend }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(series) { item in
                ForEach(Array(item.values.enumerated()), id: \.offset) { point in
                    let position = xPosition(point.offset, of: item.values.count)
                    AreaMark(x: .value("Sample", position), y: .value(item.name, point.element),
                             series: .value("Series", item.name), stacking: .unstacked)
                        .interpolationMethod(.monotone)
                        .foregroundStyle(item.color.opacity(0.35).gradient)
                    LineMark(x: .value("Sample", position), y: .value(item.name, point.element),
                             series: .value("Series", "line-\(item.name)"))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(item.color)
                }
            }
            if let index = hoverIndex {
                RuleMark(x: .value("Sample", xPosition(index, of: count)))
                    .foregroundStyle(.secondary.opacity(0.6))
                    // Inside the plot area, so showing it never changes the popup layout.
                    .annotation(position: .overlay, alignment: .top, spacing: 2,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text(readout(at: index))
                            .font(.caption2.monospacedDigit())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.regularMaterial, in: .capsule)
                    }
            }
        }
        .chartXScale(domain: 0...(Monitor.historyLength - 1))
        .chartYScale(domain: 0...yMax)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, yMax / 2, yMax]) { value in
                AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                AxisValueLabel {
                    if let number = value.as(Double.self) { Text(format(number)).font(.caption2) }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(.rect)
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location): hoverIndex = index(at: location, proxy: proxy, geometry: geometry)
                        case .ended: hoverIndex = nil
                        }
                    }
            }
        }
        .frame(height: 120)
    }

    private func xPosition(_ index: Int, of count: Int) -> Int {
        History.xPosition(index: index, count: count, length: Monitor.historyLength)
    }

    private func index(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Int? {
        guard !series.allSatisfy(\.values.isEmpty), let frame = proxy.plotFrame else { return nil }
        let plotX = location.x - geometry[frame].origin.x
        guard let sample: Double = proxy.value(atX: plotX) else { return nil }
        return History.index(position: Int(sample.rounded()), count: count, length: Monitor.historyLength)
    }

    private func readout(at index: Int) -> String {
        let age = Format.ago(seconds: Double(lastIndex - index) * interval)
        let values = series.compactMap { item in item.values.indices.contains(index) ? item.values[index] : nil }
        let text = values.map(format).joined(separator: " / ")
        return "\(text) \u{00B7} \(age)"
    }

    private var legend: some View {
        HStack(spacing: 10) {
            ForEach(series) { item in
                HStack(spacing: 4) {
                    Circle().fill(item.color).frame(width: 7, height: 7)
                    Text(item.name).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}
