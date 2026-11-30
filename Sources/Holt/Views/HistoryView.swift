import HoltCore
import SwiftUI

struct HistoryView: View {
    let model: AppModel

    @State private var displayedMonth: Date = Date()
    @State private var selectedDay: String = HoltDay.key(for: .now)
    @State private var activeDays: Set<String> = []
    @State private var monthFocusByDay: [String: Int] = [:]
    @State private var monthFocusTotalSec: Int = 0
    @State private var dayTasks: [TaskItem] = []
    @State private var daySessions: [SessionRecord] = []
    @State private var dayApps: [AppSpanRecord] = []
    @State private var dayWebs: [WebSpanRecord] = []
    @State private var dayProcrastination: [ProcrastinationEventRecord] = []
    @State private var dayObservations: [ScreenObservationRecord] = []
    @State private var dayNote: String = ""
    @State private var daySummary: DayStatsSummary?

    private let calendar = Calendar.current

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            calendarCard
                .frame(width: 316)
            dayDetailCard
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .onAppear { reload() }
        .onChange(of: selectedDay) { _, _ in reloadDay() }
        .onChange(of: displayedMonth) { _, _ in reloadMonth() }
    }

    private var calendarCard: some View {
        let todayKey = HoltDay.key(for: .now)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.borderless)
                Spacer()
                Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                    .font(.headline)
                Spacer()
                Button { shiftMonth(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.borderless)
            }

            let weekdays = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(weekdays, id: \.self) { wd in
                    Text(wd)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(monthCells) { cell in
                    if let key = cell.dayKey, let num = cell.dayNumber {
                        let isSelected = key == selectedDay
                        let isToday = key == todayKey
                        let focusSec = monthFocusByDay[key] ?? 0
                        let hasActivity = activeDays.contains(key) || focusSec > 0
                        let heatAlpha = focusSec > 0 ? min(0.45, 0.12 + 0.33 * (Double(focusSec) / 10800.0)) : 0

                        Button {
                            selectedDay = key
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(num)")
                                    .font(.caption.weight(isToday || isSelected ? .semibold : .regular).monospacedDigit())
                                Circle()
                                    .fill(hasActivity ? Color.orange : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(
                                isSelected
                                    ? Color.orange.opacity(0.24)
                                    : (heatAlpha > 0 ? Color.orange.opacity(heatAlpha) : Color.clear),
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7)
                                    .strokeBorder(
                                        isSelected ? Color.orange : (isToday ? Color.accentColor.opacity(0.65) : .clear),
                                        lineWidth: 1.2
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 32)
                    }
                }
            }

            Divider()

            HStack {
                Text("Month focus: \(TimeFormat.duration(TimeInterval(monthFocusTotalSec)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if selectedDay != todayKey {
                    Button("Jump to Today") {
                        displayedMonth = Date()
                        selectedDay = todayKey
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private var dayDetailCard: some View {
        let hasAnyData = !dayTasks.isEmpty || !daySessions.isEmpty || !dayApps.isEmpty || !dayWebs.isEmpty || !dayNote.isEmpty

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TimeFormat.dayDisplay(selectedDay))
                        .font(.title3.weight(.semibold))
                    Text(selectedDay)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if let summary = daySummary {
                    HStack(spacing: 10) {
                        dayMetricPill(symbol: "flame.fill", tint: .orange, text: TimeFormat.duration(TimeInterval(summary.focusSeconds)))
                        dayMetricPill(symbol: "checkmark.circle", tint: .teal, text: "\(summary.sessionsCompleted) sessions")
                        dayMetricPill(symbol: "checklist", tint: .indigo, text: "\(summary.tasksDone) done")
                    }
                }
            }

            if !hasAnyData {
                HoltEmptyState(
                    symbol: "calendar.badge.clock",
                    title: "Nothing logged for this day",
                    subtitle: "Tasks, focus sessions, and tracked activity will show up here automatically."
                )
                .holtSurface(cornerRadius: 12)
            } else {
                if !dayNote.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Scratchpad")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(dayNote)
                            .font(.callout)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Tasks (\(dayTasks.count))").font(.headline)
                    if dayTasks.isEmpty {
                        Text("No tasks recorded on this day.").font(.callout).foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(dayTasks.enumerated()), id: \.element.id) { index, task in
                                if index > 0 { Divider().padding(.leading, 32) }
                                HStack(spacing: 8) {
                                    Image(systemName: taskSymbol(task.taskStatus))
                                        .font(.caption)
                                        .foregroundStyle(taskColor(task.taskStatus))
                                        .frame(width: 18)
                                    Text(task.title)
                                        .font(.callout)
                                        .strikethrough(task.taskStatus == .done || task.taskStatus == .abandoned)
                                        .foregroundStyle(task.taskStatus.isTerminal ? .secondary : .primary)
                                    Spacer()
                                    if let reason = task.skipReason, !reason.isEmpty {
                                        Text(reason)
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Text(task.taskStatus.title)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                            }
                        }
                        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Sessions (\(daySessions.count))").font(.headline)
                    if daySessions.isEmpty {
                        Text("No sessions recorded on this day.").font(.callout).foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(daySessions.enumerated()), id: \.element.id) { index, s in
                                if index > 0 { Divider() }
                                HStack(spacing: 8) {
                                    Text(Date(timeIntervalSince1970: TimeInterval(s.startedAt)), style: .time)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 58, alignment: .leading)
                                    Text(sessionKindLabel(s.kind))
                                        .font(.callout.weight(.medium))
                                    Text("· \(TimeFormat.duration(TimeInterval(s.activeSec)))")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(sessionEndLabel(s.endReason))
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                            }
                        }
                        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                if !topApps.isEmpty || !topSites.isEmpty {
                    HStack(alignment: .top, spacing: 14) {
                        usageColumn(title: "Apps", items: topApps, ruleKind: .bundle)
                        usageColumn(title: "Websites", items: topSites, ruleKind: .domain)
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
                }

                if !dayProcrastination.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Procrastination events (\(dayProcrastination.count))").font(.headline)
                        ForEach(dayProcrastination.prefix(6)) { ev in
                            HStack {
                                Circle().fill(.orange).frame(width: 6, height: 6)
                                Text(ev.subject ?? ev.kind).font(.caption)
                                Spacer()
                                Text("level \(ev.severity)")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
                }

                if !dayObservations.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("On-device screen checks (\(dayObservations.count))").font(.headline)
                        ForEach(dayObservations.prefix(8)) { obs in
                            HStack {
                                Text(obs.label ?? "other")
                                    .font(.caption.weight(.medium))
                                if let onTask = obs.onTask {
                                    Text("on task: \(onTask)")
                                        .font(.caption2)
                                        .foregroundStyle(onTask == "yes" ? .green : (onTask == "no" ? .red : .secondary))
                                }
                                Spacer()
                                if let kw = obs.keywords, !kw.isEmpty {
                                    Text(kw)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(16)
        .holtSurface(cornerRadius: 16)
    }

    private func dayMetricPill(symbol: String, tint: Color, text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: Capsule())
    }

    private func usageColumn(title: String, items: [UsageItem], ruleKind: RuleKind) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            if items.isEmpty {
                Text("None recorded").font(.caption).foregroundStyle(.tertiary)
            } else {
                ForEach(items.prefix(6)) { item in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(item.category == "productive" ? Color.green : (item.category == "distracting" ? Color.red : Color.gray))
                            .frame(width: 6, height: 6)
                        Text(item.label).font(.caption).lineLimit(1)
                        Spacer()
                        Text(TimeFormat.duration(TimeInterval(item.seconds)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if item.category == ActivityCategory.distracting.rawValue {
                            Button("Work") {
                                model.addCategoryRule(kind: ruleKind, pattern: item.key, category: .productive)
                                reloadDay()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct UsageItem: Identifiable {
        let id: String
        let key: String
        let label: String
        let seconds: Int
        let category: String
    }

    private var topApps: [UsageItem] {
        var totals: [String: (name: String, sec: Int, cat: String)] = [:]
        for span in dayApps {
            let dur = Int(max(0, span.endedAt - span.startedAt))
            var entry = totals[span.bundleId] ?? (span.appName, 0, span.category ?? "neutral")
            entry.sec += dur
            entry.cat = span.category ?? entry.cat
            totals[span.bundleId] = entry
        }
        return totals.map { UsageItem(id: $0.key, key: $0.key, label: $0.value.name, seconds: $0.value.sec, category: $0.value.cat) }
            .sorted { $0.seconds > $1.seconds }
    }

    private var topSites: [UsageItem] {
        var totals: [String: (sec: Int, cat: String)] = [:]
        for span in dayWebs {
            let dur = Int(max(0, span.endedAt - span.startedAt))
            var entry = totals[span.domain] ?? (0, span.category ?? "neutral")
            entry.sec += dur
            entry.cat = span.category ?? entry.cat
            totals[span.domain] = entry
        }
        return totals.map { UsageItem(id: $0.key, key: $0.key, label: $0.key, seconds: $0.value.sec, category: $0.value.cat) }
            .sorted { $0.seconds > $1.seconds }
    }

    private struct CalendarCell: Identifiable {
        let id: String
        let dayKey: String?
        let dayNumber: Int?
    }

    private var monthCells: [CalendarCell] {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonth)
        guard let firstOfMonth = calendar.date(from: comps),
              let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth) - 1
        var cells: [CalendarCell] = (0..<firstWeekday).map { CalendarCell(id: "empty-\($0)", dayKey: nil, dayNumber: nil) }
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        for day in range {
            let key = String(format: "%04d-%02d-%02d", y, m, day)
            cells.append(CalendarCell(id: key, dayKey: key, dayNumber: day))
        }
        return cells
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = next
        }
    }

    private func reload() {
        _ = try? model.rollupEngine.recomputeDay(HoltDay.key(for: .now))
        reloadMonth()
        reloadDay()
    }

    private func reloadMonth() {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonth)
        let prefix = String(format: "%04d-%02d-", comps.year ?? 2026, comps.month ?? 1)
        activeDays = (try? model.store.daysWithActivity(inMonthPrefix: prefix)) ?? []
        if let report = try? model.statsQuery.report(fromDay: "\(prefix)01", toDay: "\(prefix)31", tone: model.toneBand) {
            var map: [String: Int] = [:]
            var total = 0
            for rollup in report.dailyRollups {
                map[rollup.day] = rollup.focusSec
                total += rollup.focusSec
            }
            monthFocusByDay = map
            monthFocusTotalSec = total
        } else {
            monthFocusByDay = [:]
            monthFocusTotalSec = 0
        }
    }

    private func reloadDay() {
        dayTasks = (try? model.store.fetchTasks(day: selectedDay)) ?? []
        daySessions = (try? model.store.fetchSessions(day: selectedDay)) ?? []
        dayApps = (try? model.spanStore.fetchAppSpans(day: selectedDay)) ?? []
        dayWebs = (try? model.spanStore.fetchWebSpans(day: selectedDay)) ?? []
        dayProcrastination = (try? model.spanStore.fetchProcrastinationEvents(day: selectedDay)) ?? []
        dayObservations = (try? model.screenStore.fetchObservations(day: selectedDay)) ?? []
        dayNote = (try? model.store.fetchDayNote(day: selectedDay)) ?? ""
        daySummary = try? model.store.daySummary(day: selectedDay)
    }

    private func sessionKindLabel(_ kind: String) -> String {
        switch kind {
        case "work": "Deep Work"
        case "short_break": "Short Break"
        case "long_break": "Long Break"
        default: kind.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private func sessionEndLabel(_ endReason: String?) -> String {
        switch endReason {
        case "completed": "Completed"
        case "ended_early": "Ended early"
        case "break": "Took break"
        case nil: "Active"
        default: endReason?.replacingOccurrences(of: "_", with: " ").capitalized ?? "Active"
        }
    }

    private func taskSymbol(_ status: TaskStatus) -> String {
        switch status {
        case .todo: "circle"
        case .doing: "circle.inset.filled"
        case .done: "checkmark.circle.fill"
        case .skipped: "arrow.uturn.right.circle"
        case .abandoned: "xmark.circle"
        }
    }

    private func taskColor(_ status: TaskStatus) -> Color {
        switch status {
        case .todo: .secondary
        case .doing: .orange
        case .done: .green
        case .skipped: .yellow
        case .abandoned: .red
        }
    }
}
