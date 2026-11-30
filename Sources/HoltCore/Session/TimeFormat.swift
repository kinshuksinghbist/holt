import Foundation

public enum TimeFormat {
    /// `mm:ss`, or `h:mm:ss` at an hour or more. Rounds up so 0.2 s left shows 00:01.
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%02d:%02d", m, s)
    }

    /// Compact duration for summaries: `0m`, `25m`, `1h`, `1h 5m`.
    public static func duration(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int(max(0, seconds) / 60)
        let h = totalMinutes / 60, m = totalMinutes % 60
        if h == 0 { return "\(m)m" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    /// Human-readable day label for History headers (`Today · Nov 30`, `Yesterday · Nov 29`, `Mon, Nov 30`).
    public static func dayDisplay(
        _ dayKey: String,
        relativeTo todayKey: String = HoltDay.key(for: .now),
        calendar: Calendar = .current
    ) -> String {
        guard let date = HoltDay.date(fromKey: dayKey, calendar: calendar) else { return dayKey }
        let shortMonthDay = date.formatted(.dateTime.month(.abbreviated).day())
        if dayKey == todayKey {
            return "Today · \(shortMonthDay)"
        }
        if let yesterdayKey = HoltDay.addingDays(-1, toKey: todayKey, calendar: calendar), dayKey == yesterdayKey {
            return "Yesterday · \(shortMonthDay)"
        }
        let weekday = date.formatted(.dateTime.weekday(.abbreviated))
        return "\(weekday), \(shortMonthDay)"
    }

    /// Compact 12-hour axis label (`12a`, `6a`, `12p`, `6p`).
    public static func shortHour(_ hour: Int) -> String {
        let normalized = ((hour % 24) + 24) % 24
        switch normalized {
        case 0: return "12a"
        case 1..<12: return "\(normalized)a"
        case 12: return "12p"
        default: return "\(normalized - 12)p"
        }
    }

    /// Calendar-aligned week column index for activity heatmaps starting on `calendar.firstWeekday`.
    public static func heatmapWeekIndex(
        day: Date,
        rangeStart: Date,
        calendar: Calendar = .current
    ) -> Int {
        let startDay = calendar.startOfDay(for: rangeStart)
        let weekday = calendar.component(.weekday, from: startDay)
        let leadDays = (weekday - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -leadDays, to: startDay) else {
            return 0
        }
        let targetDay = calendar.startOfDay(for: day)
        let diff = calendar.dateComponents([.day], from: gridStart, to: targetDay).day ?? 0
        return max(0, diff / 7)
    }
}
