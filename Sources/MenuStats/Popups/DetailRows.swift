import SwiftUI

/// Label on the left, monospaced value on the right.
struct DetailRow<Value: View>: View {
    let label: String
    let value: Value

    init(label: String, @ViewBuilder value: () -> Value) {
        self.label = label
        self.value = value()
    }

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            value.monospacedDigit()
        }
        .font(.callout)
    }
}

extension DetailRow where Value == Text {
    init(label: String, value: String) {
        self.init(label: label) { Text(value) }
    }
}

/// Thin horizontal capacity bar: blue, then orange, then red as it fills. Not the accent colour,
/// which can itself be orange and read as a warning.
struct CapacityBar: View {
    let fraction: Double

    var body: some View {
        ProgressView(value: min(max(fraction, 0), 1))
            .tint(fraction > 0.9 ? .red : fraction > 0.75 ? .orange : .blue)
    }
}

/// Small caption heading for a group of rows.
struct DetailHeading: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
    }
}
