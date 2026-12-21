import Foundation

/// Weekly hours. If the end is not after the start, the period runs into the
/// next day and belongs to the day it started on.
public struct Schedule: Codable, Equatable, Sendable {
    public var enabled: Bool
    /// Calendar weekdays: 1 is Sunday, 7 is Saturday.
    public var weekdays: Set<Int>
    public var startMinute: Int
    public var endMinute: Int

    public init(enabled: Bool = false, weekdays: Set<Int> = [2, 3, 4, 5, 6], startMinute: Int = 540, endMinute: Int = 1080) {
        self.enabled = enabled
        self.weekdays = weekdays.filter { (1...7).contains($0) }
        self.startMinute = min(max(startMinute, 0), 1439)
        self.endMinute = min(max(endMinute, 0), 1439)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Schedule()
        self.init(enabled: try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled,
                  weekdays: try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? d.weekdays,
                  startMinute: try c.decodeIfPresent(Int.self, forKey: .startMinute) ?? d.startMinute,
                  endMinute: try c.decodeIfPresent(Int.self, forKey: .endMinute) ?? d.endMinute)
    }

    public func isActive(at date: Date, calendar: Calendar = .current) -> Bool {
        periods(around: date, days: -1...0, calendar: calendar).contains { $0.start <= date && date < $0.end }
    }

    /// The next moment the schedule starts or ends.
    public func nextBoundary(after date: Date, calendar: Calendar = .current) -> Date? {
        periods(around: date, days: -1...7, calendar: calendar)
            .flatMap { [$0.start, $0.end] }
            .filter { $0 > date }
            .min()
    }

    private func periods(around date: Date, days: ClosedRange<Int>, calendar: Calendar) -> [(start: Date, end: Date)] {
        guard enabled else { return [] }
        let today = calendar.startOfDay(for: date)
        return days.compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  weekdays.contains(calendar.component(.weekday, from: day)),
                  let endDay = calendar.date(byAdding: .day, value: endMinute > startMinute ? 0 : 1, to: day),
                  let start = calendar.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: day),
                  let end = calendar.date(bySettingHour: endMinute / 60, minute: endMinute % 60, second: 0, of: endDay)
            else { return nil }
            return (start, end)
        }
    }
}
