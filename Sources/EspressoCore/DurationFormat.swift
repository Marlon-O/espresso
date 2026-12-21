import Foundation

public enum DurationFormat {
    /// One year. Keeps absurd input from overflowing date maths.
    public static let maximum: TimeInterval = 365 * 86_400

    public static let presets: [TimeInterval] = [900, 1800, 3600, 7200, 14_400, 28_800]

    /// Accepts "2h", "90m", "1h30m", "30s", "1d", or a bare number of minutes.
    public static func parse(_ text: String) -> TimeInterval? {
        let input = text.lowercased().filter { !$0.isWhitespace }
        guard !input.isEmpty else { return nil }
        let units: [Character: Double] = ["d": 86_400, "h": 3600, "m": 60, "s": 1]
        var total = 0.0
        var digits = ""
        for ch in input {
            if ch.isASCII, ch.isNumber {
                digits.append(ch)
            } else {
                guard let unit = units[ch], let value = Double(digits) else { return nil }
                total += value * unit
                digits = ""
            }
        }
        if !digits.isEmpty {
            // A trailing number is only valid alone: "45" is minutes, "1h30" is ambiguous.
            guard digits.count == input.count, let minutes = Double(digits) else { return nil }
            total = minutes * 60
        }
        return total > 0 ? min(total, maximum) : nil
    }

    private static func parts(_ interval: TimeInterval) -> (h: Int, m: Int, s: Int) {
        let total = Int(min(max(0, interval), maximum))
        return (total / 3600, total % 3600 / 60, total % 60)
    }

    /// "1:42" (hours:minutes) or "2:05" (minutes:seconds) for the menu bar.
    public static func compact(_ interval: TimeInterval) -> String {
        let (h, m, s) = parts(interval)
        return h > 0 ? String(format: "%d:%02d", h, m) : String(format: "%d:%02d", m, s)
    }

    /// "1:42:10" or "2:05".
    public static func full(_ interval: TimeInterval) -> String {
        let (h, m, s) = parts(interval)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// "1 hour 30 minutes".
    public static func label(_ interval: TimeInterval) -> String {
        let (h, m, s) = parts(interval)
        func unit(_ n: Int, _ name: String) -> String? { n == 0 ? nil : "\(n) \(name)\(n == 1 ? "" : "s")" }
        let words = [unit(h, "hour"), unit(m, "minute"), unit(s, "second")].compactMap { $0 }
        return words.isEmpty ? "0 seconds" : words.joined(separator: " ")
    }
}

public struct ClockTime: Equatable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    /// Accepts "18:00", "6pm" and "6:30pm".
    public static func parse(_ text: String) -> ClockTime? {
        var input = text.lowercased().filter { !$0.isWhitespace }
        var suffix: String?
        for s in ["am", "pm"] where input.hasSuffix(s) {
            suffix = s
            input.removeLast(2)
        }
        let fields = input.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              fields.count == 2 || (fields.count == 1 && suffix != nil),
              var hour = Int(fields[0]),
              let minute = fields.count == 2 ? Int(fields[1]) : 0,
              minute < 60 else { return nil }
        if let suffix {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (suffix == "pm" ? 12 : 0)
        }
        return hour < 24 ? ClockTime(hour: hour, minute: minute) : nil
    }

    public func next(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: date, matching: DateComponents(hour: hour, minute: minute, second: 0),
                          matchingPolicy: .nextTime) ?? date.addingTimeInterval(86_400)
    }
}
