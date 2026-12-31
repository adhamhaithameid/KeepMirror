import Foundation

// MARK: - Achievement

enum Achievement: String, CaseIterable, Codable, Identifiable {
    case firstLook, firstShot, shutterbug, photographer, regular, threeDayStreak, weekStreak, monthStreak

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstLook:      "First Look"
        case .firstShot:      "Say Cheese"
        case .shutterbug:     "Shutterbug"
        case .photographer:   "Photographer"
        case .regular:        "Regular"
        case .threeDayStreak: "Warming Up"
        case .weekStreak:     "Camera Ready"
        case .monthStreak:    "Mirror Master"
        }
    }

    var detail: String {
        switch self {
        case .firstLook:      "Open the mirror once."
        case .firstShot:      "Capture your first photo."
        case .shutterbug:     "Capture 25 photos."
        case .photographer:   "Capture 100 photos."
        case .regular:        "Open the mirror 100 times."
        case .threeDayStreak: "Use the mirror 3 days in a row."
        case .weekStreak:     "Use the mirror 7 days in a row."
        case .monthStreak:    "Use the mirror 30 days in a row."
        }
    }

    var symbol: String {
        switch self {
        case .firstLook:      "eye.fill"
        case .firstShot:      "camera.fill"
        case .shutterbug:     "camera.on.rectangle.fill"
        case .photographer:   "photo.stack.fill"
        case .regular:        "repeat"
        case .threeDayStreak: "flame"
        case .weekStreak:     "flame.fill"
        case .monthStreak:    "crown.fill"
        }
    }

    /// Current progress and the goal that unlocks the achievement.
    func progress(in stats: UsageStats) -> (value: Int, goal: Int) {
        switch self {
        case .firstLook:      (stats.opens, 1)
        case .firstShot:      (stats.photos, 1)
        case .shutterbug:     (stats.photos, 25)
        case .photographer:   (stats.photos, 100)
        case .regular:        (stats.opens, 100)
        case .threeDayStreak: (stats.bestStreak, 3)
        case .weekStreak:     (stats.bestStreak, 7)
        case .monthStreak:    (stats.bestStreak, 30)
        }
    }

    func isUnlocked(in stats: UsageStats) -> Bool {
        let p = progress(in: stats)
        return p.value >= p.goal
    }
}

// MARK: - UsageStats

/// Local-only usage counters. Never leaves the Mac.
struct UsageStats: Codable, Equatable {
    var opens = 0
    var photos = 0
    var bestStreak = 0
    private(set) var streak = 0
    private(set) var lastActiveDay: Date?

    enum Event { case open, photo }

    /// Records an event and returns the achievements it unlocked.
    @discardableResult
    mutating func record(_ event: Event, on date: Date = Date(), calendar: Calendar = .current) -> [Achievement] {
        let before = Set(Achievement.allCases.filter { $0.isUnlocked(in: self) })

        switch event {
        case .open:  opens += 1
        case .photo: photos += 1
        }

        let today = calendar.startOfDay(for: date)
        if let last = lastActiveDay {
            let gap = calendar.dateComponents([.day], from: last, to: today).day ?? 0
            if gap == 1 { streak += 1 } else if gap > 1 { streak = 1 }
        } else {
            streak = 1
        }
        lastActiveDay = max(today, lastActiveDay ?? today)
        bestStreak = max(bestStreak, streak)

        return Achievement.allCases.filter { $0.isUnlocked(in: self) && !before.contains($0) }
    }

    /// The streak as of `date`: zero once a full day has been missed.
    func currentStreak(on date: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let last = lastActiveDay else { return 0 }
        let gap = calendar.dateComponents([.day], from: last, to: calendar.startOfDay(for: date)).day ?? 0
        return gap > 1 ? 0 : streak
    }
}

// MARK: - Persistence

extension UsageStats {
    private static let key = "usageStats"

    static func load(from defaults: UserDefaults) -> UsageStats {
        guard let data = defaults.data(forKey: key),
              let stats = try? JSONDecoder().decode(UsageStats.self, from: data) else { return UsageStats() }
        return stats
    }

    func save(to defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}
