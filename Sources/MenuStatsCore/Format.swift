import Foundation

public enum Format {
    public static func bytes(_ value: Double) -> String {
        scaled(value, base: 1000)
    }

    /// RAM is sized in binary units (36 GB = 36 × 1024³ bytes).
    public static func memory(_ value: Double) -> String {
        scaled(value, base: 1024)
    }

    private static func scaled(_ value: Double, base: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = value
        var unit = 0
        // Compare after rounding to one decimal, so 999.96 KB shows as "1.0 MB", not "1000.0 KB".
        while (value * 10).rounded() >= base * 10 && unit < units.count - 1 {
            value /= base
            unit += 1
        }
        return unit == 0 ? "\(Int(value)) B" : String(format: "%.1f %@", value, units[unit])
    }

    public static func rate(_ bytesPerSecond: Double) -> String {
        bytes(bytesPerSecond) + "/s"
    }

    public static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    /// Whole percent, or an em dash when unavailable.
    public static func labelPercent(_ fraction: Double?) -> String {
        fraction.map(percent) ?? "\u{2014}"
    }

    /// Degrees Celsius with one decimal, or an em dash when unavailable.
    public static func temperature(_ celsius: Double?) -> String {
        celsius.map { String(format: "%.1f \u{00B0}C", $0) } ?? "\u{2014}"
    }

    /// A whole number of hours or days, e.g. "1 hour", "7 days".
    public static func period(seconds: Double) -> String {
        let hours = Int(seconds / 3600)
        let (count, unit) = hours < 24 ? (hours, "hour") : (hours / 24, "day")
        return count == 1 ? "1 \(unit)" : "\(count) \(unit)s"
    }

    /// Age of a sample, e.g. "now", "12s ago", "2m 5s ago".
    public static func ago(seconds: Double) -> String {
        let total = Int(max(seconds, 0).rounded())
        if total == 0 { return "now" }
        if total < 60 { return "\(total)s ago" }
        return "\(total / 60)m \(total % 60)s ago"
    }
}
