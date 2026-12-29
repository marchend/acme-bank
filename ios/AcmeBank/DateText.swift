import Foundation

/// Dates as text, the same on every device.
///
/// Always UTC and always the same wording, so a transaction posted at
/// `2026-06-07T13:11:00Z` reads `Jun 7, 2026` whatever the device's region or
/// time zone.
enum DateText {
    /// `Jun 7, 2026`
    static func day(_ date: Date) -> String {
        dayFormatter.string(from: date)
    }

    /// `Jun 7, 2026 at 13:11 UTC`
    static func dayAndTime(_ date: Date) -> String {
        dayAndTimeFormatter.string(from: date)
    }

    private static let dayFormatter = formatter("MMM d, yyyy")
    private static let dayAndTimeFormatter = formatter("MMM d, yyyy 'at' HH:mm 'UTC'")

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = format
        return formatter
    }
}
