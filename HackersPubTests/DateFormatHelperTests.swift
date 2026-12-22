import Foundation
@testable import HackersPub
import Testing

struct DateFormatHelperTests {
    private let english = Locale(identifier: "en_US")

    @Test func parsesFractionalAndWholeSecondISO8601Timestamps() {
        let calendar = gregorianCalendar(in: .gmt)
        let now = date(.init(2025, 1, 1, 12, 0), calendar: calendar)

        let wholeSecond = DateFormatHelper.relativeTime(
            from: "2025-01-01T11:59:00Z",
            now: now,
            calendar: calendar,
            locale: english
        )
        let fractionalSecond = DateFormatHelper.relativeTime(
            from: "2025-01-01T11:59:00.500Z",
            now: now,
            calendar: calendar,
            locale: english
        )

        #expect(wholeSecond == "1 minute ago")
        #expect(fractionalSecond == "Just now")
    }

    @Test(arguments: [
        "2025-01-01T11:59:00Z", "2025-01-01T11:59:00.5Z", "2025-01-01T11:59:00.500Z",
        "2025-01-01T11:59:00.123456Z", "2025-01-01T11:59:00+09:00", "2025-01-01T11:59:00.250-05:30",
        "2024-02-29T23:59:59Z", "2025-01-01T11:59:00", "2025-01-01 11:59:00Z", "2025-01-01",
        "2025-13-01T00:00:00Z", "not-a-date", ""
    ])
    func parsingAgreesWithTheSystemFormatter(_ timestamp: String) throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fractional = formatter.date(from: timestamp)
        formatter.formatOptions = [.withInternetDateTime]
        let expected = fractional ?? formatter.date(from: timestamp)

        let parsed = DateFormatHelper.parseISO8601(timestamp)

        #expect((parsed == nil) == (expected == nil))
        if let parsed, let expected {
            #expect(abs(parsed.timeIntervalSince(expected)) < 0.001)
        }
    }

    @Test func invalidBackendTimestampsUseLocalizedFallbackInsteadOfRawValues() {
        let calendar = gregorianCalendar(in: .gmt)
        let rawTimestamp = "not-a-date-from-the-backend"

        let relative = DateFormatHelper.relativeTime(
            from: rawTimestamp,
            now: date(.init(2025, 1, 1, 12, 0), calendar: calendar),
            calendar: calendar,
            locale: english
        )
        let full = DateFormatHelper.fullDateTime(
            from: rawTimestamp,
            calendar: calendar,
            locale: english
        )

        #expect(relative == "Date unavailable")
        #expect(full == "Date unavailable")
        #expect(!relative.contains(rawTimestamp))
        #expect(!full.contains(rawTimestamp))
    }

    @Test func injectedLocaleControlsRelativeAndFullDateFormatting() {
        let calendar = gregorianCalendar(in: .gmt)
        let now = date(.init(2025, 1, 1, 12, 0), calendar: calendar)
        let korean = Locale(identifier: "ko_KR")
        let timestamp = "2025-01-01T11:59:00Z"

        #expect(
            DateFormatHelper.relativeTime(
                from: timestamp,
                now: now,
                calendar: calendar,
                locale: korean
            ) == "1분 전"
        )

        let instant = date(.init(2025, 1, 1, 11, 59), calendar: calendar)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = korean
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        #expect(
            DateFormatHelper.fullDateTime(
                from: timestamp,
                calendar: calendar,
                locale: korean
            ) == formatter.string(from: instant)
        )
    }

    @Test func futureAndExactMinuteHourBoundariesDoNotProduceNegativePastTense() {
        let calendar = gregorianCalendar(in: .gmt)
        let now = date(.init(2025, 1, 1, 12, 0), calendar: calendar)

        #expect(
            DateFormatHelper.relativeTime(
                from: "2025-01-01T12:01:00Z",
                now: now,
                calendar: calendar,
                locale: english
            ) == "Just now"
        )
        #expect(
            DateFormatHelper.relativeTime(
                from: "2025-01-01T11:59:00Z",
                now: now,
                calendar: calendar,
                locale: english
            ) == "1 minute ago"
        )
        #expect(
            DateFormatHelper.relativeTime(
                from: "2025-01-01T11:00:00Z",
                now: now,
                calendar: calendar,
                locale: english
            ) == "1 hour ago"
        )
    }

    @Test func calendarUnitsRespectDSTMonthAndLeapYearBoundaries() throws {
        let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let calendar = gregorianCalendar(in: pacific)

        let daylightSavingNow = date(.init(2025, 3, 10, 12, 0), calendar: calendar)
        #expect(
            DateFormatHelper.relativeTime(
                from: "2025-03-09T19:00:00Z",
                now: daylightSavingNow,
                calendar: calendar,
                locale: english
            ) == "1 day ago"
        )

        let monthNow = date(.init(2025, 3, 31, 12, 0), calendar: calendar)
        #expect(
            DateFormatHelper.relativeTime(
                from: "2025-02-28T20:00:00Z",
                now: monthNow,
                calendar: calendar,
                locale: english
            ) == "1 month ago"
        )

        let leapYearNow = date(.init(2025, 2, 28, 12, 0), calendar: calendar)
        #expect(
            DateFormatHelper.relativeTime(
                from: "2024-02-29T20:00:00Z",
                now: leapYearNow,
                calendar: calendar,
                locale: english
            ) == "1 year ago"
        )
    }
}

private func gregorianCalendar(in timeZone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US_POSIX")
    calendar.timeZone = timeZone
    return calendar
}

private struct DateFields {
    let year: Int
    let month: Int
    let day: Int
    let hour: Int
    let minute: Int

    init(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) {
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
    }
}

private func date(_ fields: DateFields, calendar: Calendar) -> Date {
    calendar.date(
        from: DateComponents(
            timeZone: calendar.timeZone,
            year: fields.year,
            month: fields.month,
            day: fields.day,
            hour: fields.hour,
            minute: fields.minute
        )
    )!
}
