import XCTest

final class UsageStatsTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func day(_ n: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: n, hour: hour))!
    }

    func test_streak_counts_consecutive_days_once() {
        var stats = UsageStats()
        stats.record(.open, on: day(1, hour: 1), calendar: calendar)
        stats.record(.open, on: day(1, hour: 23), calendar: calendar)
        stats.record(.photo, on: day(2), calendar: calendar)

        XCTAssertEqual(stats.currentStreak(on: day(2), calendar: calendar), 2)
        XCTAssertEqual(stats.opens, 2)
        XCTAssertEqual(stats.photos, 1)
    }

    func test_missed_day_resets_current_streak_but_keeps_best() {
        var stats = UsageStats()
        for n in 1...3 { stats.record(.open, on: day(n), calendar: calendar) }

        XCTAssertEqual(stats.currentStreak(on: day(4), calendar: calendar), 3, "yesterday still counts")
        XCTAssertEqual(stats.currentStreak(on: day(5), calendar: calendar), 0)

        stats.record(.open, on: day(6), calendar: calendar)
        XCTAssertEqual(stats.currentStreak(on: day(6), calendar: calendar), 1)
        XCTAssertEqual(stats.bestStreak, 3)
    }

    func test_achievement_is_reported_only_when_first_unlocked() {
        var stats = UsageStats()
        XCTAssertEqual(stats.record(.open, on: day(1), calendar: calendar), [.firstLook])
        XCTAssertEqual(stats.record(.open, on: day(1), calendar: calendar), [])
        XCTAssertEqual(stats.record(.photo, on: day(1), calendar: calendar), [.firstShot])
    }

    func test_round_trips_through_defaults() {
        let suite = "KeepMirror.UsageStatsTests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(UsageStats.load(from: defaults), UsageStats())
        var stats = UsageStats()
        stats.record(.photo, on: day(1), calendar: calendar)
        stats.save(to: defaults)
        XCTAssertEqual(UsageStats.load(from: defaults), stats)
    }
}
