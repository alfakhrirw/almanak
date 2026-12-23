import Foundation
import Testing
@testable import AlmanakCore

@Suite struct DayLoads {
    private let day = DateInterval(start: Date(timeIntervalSince1970: 0), duration: 86400)
    private func hours(_ from: Double, _ to: Double) -> DateInterval { DateInterval(start: at(from), end: at(to)) }
    private func at(_ hour: Double) -> Date { day.start.addingTimeInterval(hour * 3600) }

    @Test func overlapsCountOnce() {
        #expect(DayLoad.minutes([hours(13, 14.5), hours(14, 14.5), hours(9, 10)], in: day) == 150)
    }

    @Test func onlyThePartInsideTheDayCounts() {
        #expect(DayLoad.minutes([hours(-2, 1), hours(23, 26), hours(24, 25)], in: day) == 120)
    }

    @Test(arguments: [(0, 0), (15, 1), (90, 1), (91, 2), (180, 2), (300, 3), (301, 4), (900, 4)])
    func levels(minutes: Int, level: Int) { #expect(DayLoad.level(minutes: minutes) == level) }

    @Test func busyRunsThroughBackToBackEvents() {
        #expect(DayLoad.state(at: at(9.5), [hours(9, 10), hours(10, 11)], before: day.end) == .busy(until: at(11)))
    }

    @Test func freeUntilTheNextEventOrTheEnd() {
        #expect(DayLoad.state(at: at(12), [hours(9, 10), hours(13, 14)], before: day.end) == .free(until: at(13)))
        #expect(DayLoad.state(at: at(15), [hours(9, 10), hours(13, 14)], before: day.end) == .free(until: nil))
        #expect(DayLoad.state(at: at(15), [hours(30, 31)], before: day.end) == .free(until: nil))
        #expect(DayLoad.state(at: at(10), [hours(9, 10)], before: day.end) == .free(until: nil))
    }
}
