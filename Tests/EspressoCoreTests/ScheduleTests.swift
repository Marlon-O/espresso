import Foundation
import Testing
@testable import EspressoCore

@Suite struct ScheduleTests {
    let office = Schedule(enabled: true, weekdays: [2, 3, 4, 5, 6], startMinute: 540, endMinute: 1080)
    let night = Schedule(enabled: true, weekdays: [2], startMinute: 1320, endMinute: 360)

    @Test func officeHours() {
        #expect(!office.isActive(at: at(21, 8, 59), calendar: utc))
        #expect(office.isActive(at: at(21, 9), calendar: utc))
        #expect(office.isActive(at: at(21, 17, 59), calendar: utc))
        #expect(!office.isActive(at: at(21, 18), calendar: utc))
        #expect(!office.isActive(at: at(26, 12), calendar: utc)) // Saturday
    }

    @Test func overnightBelongsToItsStartDay() {
        #expect(night.isActive(at: at(21, 23), calendar: utc))
        #expect(night.isActive(at: at(22, 5, 59), calendar: utc))   // Tuesday morning
        #expect(!night.isActive(at: at(22, 6), calendar: utc))
        #expect(!night.isActive(at: at(22, 23), calendar: utc))
        #expect(!night.isActive(at: at(21, 3), calendar: utc))      // Monday morning is Sunday's night
    }

    @Test func equalTimesMeanAllDay() {
        let all = Schedule(enabled: true, weekdays: [2], startMinute: 0, endMinute: 0)
        #expect(all.isActive(at: at(21, 0), calendar: utc))
        #expect(all.isActive(at: at(21, 23, 59), calendar: utc))
        #expect(!all.isActive(at: at(22, 0), calendar: utc))
    }

    @Test func nextBoundary() {
        #expect(office.nextBoundary(after: at(21, 8), calendar: utc) == at(21, 9))
        #expect(office.nextBoundary(after: at(21, 9), calendar: utc) == at(21, 18))
        #expect(office.nextBoundary(after: at(25, 18), calendar: utc) == at(28, 9)) // Fri -> Mon
        #expect(night.nextBoundary(after: at(22, 7), calendar: utc) == at(28, 22))  // a week away
    }

    @Test func disabledOrEmptyNeverActive() {
        var off = office; off.enabled = false
        #expect(!off.isActive(at: at(21, 12), calendar: utc))
        #expect(off.nextBoundary(after: at(21, 8), calendar: utc) == nil)
        var none = office; none.weekdays = []
        #expect(!none.isActive(at: at(21, 12), calendar: utc))
        #expect(none.nextBoundary(after: at(21, 8), calendar: utc) == nil)
    }
}
