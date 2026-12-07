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
}
