import Foundation
import Testing
@testable import AlmanakCore

/// Tuesday 22 December 2026, 10:20 in Jakarta.
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Jakarta")!
    return calendar
}()

private func date(_ string: String) -> Date {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.date(from: string.count == 10 ? string + " 00:00" : string)!
}

private func parse(_ text: String) -> ParsedEntry {
    QuickParser(calendar: calendar, now: date("2026-12-22 10:20")).parse(text)
}

@Suite struct TimedEvents {
    @Test(arguments: [
        ("Lunch with Sam Friday 1pm at Senopati", "Lunch with Sam", "2026-12-25 13:00", "2026-12-25 14:00", "Senopati"),
        ("Makan siang dengan Budi besok jam 12 di Plataran", "Makan siang dengan Budi", "2026-12-23 12:00", "2026-12-23 13:00", "Plataran"),
        ("Rapat tim Senin jam 9-10.30", "Rapat tim", "2026-12-28 09:00", "2026-12-28 10:30", nil),
        ("Standup tomorrow 9:15am for 15 minutes", "Standup", "2026-12-23 09:15", "2026-12-23 09:30", nil),
        ("Review 3-5pm tomorrow", "Review", "2026-12-23 15:00", "2026-12-23 17:00", nil),
        ("Workshop tomorrow 10-2pm", "Workshop", "2026-12-23 10:00", "2026-12-23 14:00", nil),
        ("Dinner tonight at 8", "Dinner", "2026-12-22 20:00", "2026-12-22 21:00", nil),
        ("Nonton lusa jam 7 malam selama 2 jam", "Nonton", "2026-12-24 19:00", "2026-12-24 21:00", nil),
        ("Party Dec 31 10pm to 2am", "Party", "2026-12-31 22:00", "2027-01-01 02:00", nil),
        ("Dentist 5/1/2027 14.30", "Dentist", "2027-01-05 14:30", "2027-01-05 15:30", nil),
        ("Coffee next Friday at noon", "Coffee", "2027-01-01 12:00", "2027-01-01 13:00", nil),
        ("Olahraga besok pagi", "Olahraga", "2026-12-23 09:00", "2026-12-23 10:00", nil),
        ("Call Ibu in 30 minutes", "Call Ibu", "2026-12-22 10:50", "2026-12-22 11:50", nil),
        ("Telepon bank 2 jam lagi", "Telepon bank", "2026-12-22 12:20", "2026-12-22 13:20", nil),
        ("Gym at 8", "Gym", "2026-12-23 08:00", "2026-12-23 09:00", nil),
        ("Lunch at Senopati with Sam tomorrow 1pm", "Lunch with Sam", "2026-12-23 13:00", "2026-12-23 14:00", "Senopati"),
        ("Conference Dec 28 9am to Dec 30 5pm", "Conference", "2026-12-28 09:00", "2026-12-30 17:00", nil),
        ("Visit tomorrow 2pm at 10 Downing Street", "Visit", "2026-12-23 14:00", "2026-12-23 15:00", "10 Downing Street"),
        ("Rapat besok jam 3", "Rapat", "2026-12-23 15:00", "2026-12-23 16:00", nil),
        ("Catch up tomorrow 3:30", "Catch up", "2026-12-23 15:30", "2026-12-23 16:30", nil),
        ("Kelas besok jam 2-4", "Kelas", "2026-12-23 14:00", "2026-12-23 16:00", nil),
        ("Train tomorrow at 05:10", "Train", "2026-12-23 05:10", "2026-12-23 06:10", nil),
        ("Sahur besok jam 3 pagi", "Sahur", "2026-12-23 03:00", "2026-12-23 04:00", nil),
    ] as [(String, String, String, String, String?)])
    func parses(text: String, title: String, start: String, end: String, location: String?) {
        let entry = parse(text)
        #expect(entry.title == title)
        #expect(entry.start == date(start))
        #expect(entry.end == date(end))
        #expect(entry.location == location)
        #expect(!entry.isAllDay)
        #expect(entry.kind == .event)
    }
}

@Suite struct AllDayEvents {
    @Test(arguments: [
        ("Libur Natal 25 Desember", "Libur Natal", "2026-12-25", "2026-12-25"),
        ("Bali trip 24-26 Dec", "Bali trip", "2026-12-24", "2026-12-26"),
        ("Bali trip Dec 28 to Jan 2", "Bali trip", "2026-12-28", "2027-01-02"),
        ("Cuti Senin sampai Rabu", "Cuti", "2026-12-28", "2026-12-30"),
        ("Birthday Mar 3", "Birthday", "2027-03-03", "2027-03-03"),
        ("Bayar kos tanggal 5", "Bayar kos", "2027-01-05", "2027-01-05"),
        ("Arisan minggu depan", "Arisan", "2026-12-29", "2026-12-29"),
        ("Offsite 2027-02-10 for 3 days", "Offsite", "2027-02-10", "2027-02-12"),
    ])
    func parses(text: String, title: String, start: String, end: String) {
        let entry = parse(text)
        #expect(entry.title == title)
        #expect(entry.start == date(start))
        #expect(entry.end == date(end))
        #expect(entry.isAllDay)
    }
}

@Suite struct Repeating {
    @Test func weekdayInBothLanguages() {
        let english = parse("Yoga every Monday and Thursday at 7am")
        #expect(english.recurrence == Recurrence(.weekly, weekdays: [2, 5]))
        #expect(english.start == date("2026-12-24 07:00"))
        #expect(english.title == "Yoga")
        let indonesian = parse("Futsal setiap Kamis jam 8 malam")
        #expect(indonesian.recurrence == Recurrence(.weekly, weekdays: [5]))
        #expect(indonesian.start == date("2026-12-24 20:00"))
    }

    @Test func mingguIsWeekUnlessNamedAsDay() {
        #expect(parse("Laporan setiap minggu").recurrence == Recurrence(.weekly))
        #expect(parse("Gereja setiap hari minggu jam 9").recurrence == Recurrence(.weekly, weekdays: [1]))
    }

    @Test func intervalAndEndDate() {
        let entry = parse("Payroll every 2 weeks until Mar 31 at 10am")
        #expect(entry.recurrence == Recurrence(.weekly, interval: 2, until: date("2027-03-31")))
        #expect(entry.title == "Payroll")
        #expect(entry.start == date("2026-12-23 10:00"))
    }

    @Test func startsTodayWhenStillAhead() {
        #expect(parse("Sync every Tuesday at 4pm").start == date("2026-12-22 16:00"))
        #expect(parse("Sync every Tuesday at 9am").start == date("2026-12-29 09:00"))
    }
}

@Suite struct TasksAndDetails {
    @Test func tasks() {
        let undated = parse("todo buy milk")
        #expect(undated.kind == .task)
        #expect(undated.title == "buy milk")
        #expect(undated.start == nil)
        let dated = parse("ingatkan saya bayar listrik besok jam 9 !!!")
        #expect(dated.kind == .task)
        #expect(dated.title == "bayar listrik")
        #expect(dated.start == date("2026-12-23 09:00"))
        #expect(dated.priority == 1)
    }

    @Test func alertCalendarAndLink() {
        let entry = parse("Demo tomorrow 3pm alert 10 minutes before /work https://meet.google.com/abc-defg-hij")
        #expect(entry.title == "Demo")
        #expect(entry.alertMinutes == 10)
        #expect(entry.calendarHint == "work")
        #expect(entry.url?.host() == "meet.google.com")
        #expect(entry.start == date("2026-12-23 15:00"))
    }

    @Test(arguments: ["Buy 12 eggs", "24/7 support plan", "Read chapter 10-12", "Budget Rp 12.50"])
    func leavesPlainNumbersInTitle(text: String) {
        #expect(parse(text).title == text)
    }

    @Test(arguments: ["", " ", "at", "@", "/", "!!!", "jam", "99/99", "25:99", "every", "31 Feb", "😀 besok", "until until", "- - -"])
    func neverCrashes(text: String) { _ = parse(text) }
}
