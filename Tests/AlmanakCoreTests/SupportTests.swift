import Foundation
import Testing
@testable import AlmanakCore

private let base = Date(timeIntervalSince1970: 1_800_000_000)
private func span(_ start: Double, _ end: Double) -> DateInterval {
    DateInterval(start: base.addingTimeInterval(start * 3600), end: base.addingTimeInterval(end * 3600))
}

@Test func layoutSharesWidthOnlyWithinACluster() {
    let slots = DayLayout.arrange([span(0, 2), span(1, 3), span(2, 4), span(5, 6)])
    #expect(slots.map(\.column) == [0, 1, 0, 0])
    #expect(slots.map(\.columns) == [2, 2, 2, 1])
}

@Test func findsMeetingLinks() {
    #expect(MeetingLink.find(in: ["Join https://us02web.zoom.us/j/123?pwd=x"])?.service == "Zoom")
    #expect(MeetingLink.find(in: [nil, "https://example.com", "<https://meet.google.com/abc-defg-hij>"])?.service == "Google Meet")
    #expect(MeetingLink.find(in: ["https://zoom.us.evil.com/j/1"]) == nil)
    #expect(MeetingLink.find(in: ["http://zoom.us/j/1", "https://zoom.us/"]) == nil)
}

@Test func freeSlotsAvoidBusyTimesAndWeekends() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Jakarta")!
    // Friday 25 December 2026.
    let friday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 25))!
    let hour = { (h: Double) in friday.addingTimeInterval(h * 3600) }
    let finder = Availability(calendar: calendar, startHour: 9, endHour: 12)
    let slots = finder.slots(from: friday, days: 3, duration: 3600, step: 3600, busy: [DateInterval(start: hour(10), end: hour(10.5))], now: friday)
    #expect(slots.map(\.start) == [hour(9), hour(11)])
    let text = Availability.message(for: slots, title: "kopi", calendar: calendar, indonesian: true)
    #expect(text.contains("Jumat, 25 Desember: 09.00-10.00, 11.00-12.00"))
}

@Test func lanesReuseFreeRows() {
    #expect(DayLayout.lanes([0...2, 1...1, 3...4, 2...3]) == [0, 1, 0, 1])
}
