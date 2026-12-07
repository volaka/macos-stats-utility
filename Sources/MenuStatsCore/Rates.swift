extension Stats {
    /// Counters can reset (interface restart) or wrap; report 0 instead of a negative rate.
    public static func rate(from old: UInt64, to new: UInt64, seconds: Double) -> Double {
        guard new >= old, seconds > 0 else { return 0 }
        return Double(new - old) / seconds
    }
}
