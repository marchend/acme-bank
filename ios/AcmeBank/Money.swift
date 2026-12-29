import Foundation

/// Money as text, the same on every device: `$4,287.52`, `-$612.34`, `$0.00`.
///
/// Amounts arrive as whole cents. The format is fixed here, not taken from the
/// device's region, so a screen reads the same wherever the app runs.
enum Money {
    static func format(cents: Int, currency: String = "USD") -> String {
        let magnitude = cents.magnitude
        let whole = String(magnitude / 100)
        let fraction = magnitude % 100

        var grouped = ""
        for (offset, digit) in whole.reversed().enumerated() {
            if offset > 0 && offset % 3 == 0 {
                grouped.append(",")
            }
            grouped.append(digit)
        }

        let sign = cents < 0 ? "-" : ""
        let symbol = currency == "USD" ? "$" : currency + " "
        let padding = fraction < 10 ? "0" : ""
        return sign + symbol + String(grouped.reversed()) + "." + padding + String(fraction)
    }
}
