public struct History: Equatable, Sendable {
    public let limit: Int
    public private(set) var values: [Double] = []

    public init(limit: Int) {
        self.limit = limit
    }

    public mutating func append(_ value: Double) {
        values.append(value)
        if values.count > limit { values.removeFirst(values.count - limit) }
    }

    /// Chart x for sample `index` of `count`: the newest sample sits at `length - 1`, so a short
    /// history scrolls in from the right edge. Samples beyond `length` clamp to 0.
    public static func xPosition(index: Int, count: Int, length: Int) -> Int {
        max(length - count + index, 0)
    }

    /// Inverse of `xPosition`, clamped to the available samples; nil with no samples.
    public static func index(position: Int, count: Int, length: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(max(position - max(length - count, 0), 0), count - 1)
    }
}
