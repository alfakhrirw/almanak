import AlmanakCore
import Foundation
import Testing

@Suite struct WidgetScheduleTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jakarta")!
        return calendar
    }

    @Test func aWholeDayStaysWithinTheSystemsAllowance() {
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23))!
        var now = start, updates = 0
        while now < start.addingTimeInterval(86400) { now += WidgetSchedule.wait(at: now, calendar: calendar); updates += 1 }
        #expect(updates == 64)
    }

    @Test(arguments: [8, 12, 19]) func anInvitationHalfAnHourAheadIsSeenInTheDay(hour: Int) {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: hour, minute: 59))!
        #expect(WidgetSchedule.wait(at: now, calendar: calendar) <= 15 * 60)
    }
}
