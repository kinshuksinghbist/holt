import Charts
import HoltCore
import SwiftUI

struct StatsView: View {
    let model: AppModel

    @State private var preset: StatsRangePreset = .thisWeek
    @State private var customFrom = Date.now.addingTimeInterval(-7 * 86400)
    @State private var customTo = Date.now
    @State private var heatmapMetric: HeatmapMetric = .focusMinutes
    @State private var report: StatsReport?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            rangeHeader
            if let report {
                verdictAndSummary(report)
                HStack(alignment: .top, spacing: 16) {
                    heatmapCard(report)
                        .frame(maxWidth: .infinity)
                    focusClockCard(report)
                        .frame(width: 280)
                }
                ribbonCard(report)
                hourlyBarCard(report)
                switchRiverCard(report)
                breakdownsRow(report)
                creativeSection(report)
            } else {
                ProgressView("Crunching numbers…")
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .onAppear { reload() }
        .onChange(of: preset) { _, _ in reload() }
        .onChange(of: customFrom) { _, _ in if preset == .custom { reload() } }
        .onChange(of: customTo) { _, _ in if preset == .custom { reload() } }
        .onChange(of: model.toneBand) { _, _ in reload() }
    }

    private var rangeHeader: some View {
        HStack(spacing: 12) {
            Picker("Range", selection: $preset) {
                ForEach(StatsRangePreset.allCases) { p in
                    Text(p.title).tag(p)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 520)

            if preset == .custom {
                DatePicker("From", selection: $customFrom, displayedComponents: .date)
                    .labelsHidden()
                Text("to").font(.caption).foregroundStyle(.secondary)
                DatePicker("To", selection: $customTo, displayedComponents: .date)
                    .labelsHidden()
            }

            Spacer()
            Button {
                reload()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func verdictAndSummary(_ r: StatsReport) -> some View {
        let score = max(0, min(100, r.averageFocusScore))
        let scoreColor: Color = score >= 75 ? .green : (score >= 45 ? .orange : .red)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(scoreColor.opacity(0.18), lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: CGFloat(score) / 100.0)
                        .stroke(scoreColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(score)")
                            .font(.headline.weight(.bold).monospacedDigit())
                        Text("SCORE")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 52, height: 52)
                .help(RollupEngine.scoreFormulaExplanation)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Holt's verdict")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(r.verdict)
                        .font(.callout.weight(.medium))
                }
                Spacer()
                Image(systemName: "info.circle")
                    .foregroundStyle(.tertiary)
                    .help(RollupEngine.scoreFormulaExplanation)
            }

            HStack(spacing: 10) {
                StatTile(value: TimeFormat.duration(TimeInterval(r.totalFocusSeconds)), label: "focus", symbol: "flame.fill", tint: .orange)
                StatTile(value: TimeFormat.duration(TimeInterval(r.totalDistractSeconds)), label: "distracted", symbol: "exclamationmark.triangle", tint: .red)
                StatTile(value: "\(r.sessionsDone)", label: "sessions done", symbol: "checkmark.circle.fill", tint: .teal)
                StatTile(value: "\(r.tasksDone)/\(r.tasksPlanned)", label: "tasks done", symbol: "checklist", tint: .indigo)
                StatTile(value: TimeFormat.duration(TimeInterval(r.youtubeEntertainmentSeconds)), label: "YouTube fun", symbol: "play.rectangle.fill", tint: .pink)
            }
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private struct HeatCell: Identifiable {
        let id: String
        let weekdayLabel: String
        let week: Int
        let color: Color
    }

    private let weekdayOrder = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

    private func heatmapCard(_ r: StatsReport) -> some View {
        let cells = buildHeatmapCells(r.dailyRollups)
        let tint: Color = heatmapMetric == .distractMinutes ? .red : .orange

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Activity heatmap").font(.headline)
                Spacer()
                Picker("Metric", selection: $heatmapMetric) {
                    ForEach(HeatmapMetric.allCases) { m in
                        Text(m.title).tag(m)
                    }
                }
                .labelsHidden()
                .frame(width: 145)
            }

            if cells.isEmpty {
                HoltEmptyState(
                    symbol: "square.grid.3x3",
                    title: "No daily rollups in this range yet"
                )
                .frame(height: 155)
            } else {
                Chart(cells) { cell in
                    RectangleMark(
                        x: .value("Week", cell.week),
                        y: .value("Day", cell.weekdayLabel),
                        width: .ratio(0.84),
                        height: .ratio(0.84)
                    )
                    .cornerRadius(3)
                    .foregroundStyle(cell.color)
                }
                .chartXAxis(.hidden)
                .chartYScale(domain: weekdayOrder)
                .chartYAxis {
                    AxisMarks(values: ["Su", "Tu", "Th", "Sa"])
                }
                .frame(height: 145)

                HStack(spacing: 4) {
                    Spacer()
                    Text("Less").font(.caption2).foregroundStyle(.tertiary)
                    ForEach([0.12, 0.30, 0.55, 0.80, 1.0], id: \.self) { level in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(level == 0.12 ? Color.secondary.opacity(0.14) : tint.opacity(level))
                            .frame(width: 10, height: 10)
                    }
                    Text("More").font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private func focusClockCard(_ r: StatsReport) -> some View {
        let nonZero = r.hourlyBuckets.filter { $0.focusSeconds > 0 }
        let peakBucket = r.hourlyBuckets.max { $0.focusSeconds < $1.focusSeconds }

        return VStack(alignment: .leading, spacing: 10) {
            Text("Focus clock (24 h)").font(.headline)
            if nonZero.isEmpty {
                HoltEmptyState(symbol: "clock", title: "No focus hours logged")
                    .frame(height: 165)
            } else {
                ZStack {
                    Chart(r.hourlyBuckets) { bucket in
                        SectorMark(
                            angle: .value("Hour", 1),
                            innerRadius: .ratio(0.48),
                            angularInset: 1.5
                        )
                        .foregroundStyle(
                            bucket.focusSeconds > 0
                                ? Color.orange.opacity(0.25 + 0.75 * min(1.0, Double(bucket.focusSeconds) / 3600.0))
                                : Color.secondary.opacity(0.1)
                        )
                    }
                    .frame(width: 148, height: 148)

                    VStack(spacing: 1) {
                        Text("PEAK")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        Text(peakBucket.map { TimeFormat.shortHour($0.hour) } ?? "—")
                            .font(.callout.weight(.semibold).monospacedDigit())
                    }

                    VStack {
                        Text("12a").font(.caption2).foregroundStyle(.tertiary)
                        Spacer()
                        Text("12p").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .frame(height: 174)

                    HStack {
                        Text("6p").font(.caption2).foregroundStyle(.tertiary)
                        Spacer()
                        Text("6a").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .frame(width: 196)
                }
                .frame(maxWidth: .infinity, minHeight: 168)
            }
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private func ribbonCard(_ r: StatsReport) -> some View {
        let segments = r.ribbonSegments
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("24-hour ribbon (\(TimeFormat.dayDisplay(r.toDay)))").font(.headline)
                Spacer()
                HStack(spacing: 10) {
                    legendDot("Work", .orange)
                    legendDot("Break", .teal)
                    legendDot("Distracted", .red)
                    legendDot("Idle", .gray)
                }
                .font(.caption2)
            }

            Canvas { context, size in
                drawRibbon(context: &context, size: size, segments: segments)
            }
            .frame(height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            HStack {
                Text("4a")
                Spacer()
                Text("10a")
                Spacer()
                Text("4p")
                Spacer()
                Text("10p")
                Spacer()
                Text("4a")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.tertiary)
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private func hourlyBarCard(_ r: StatsReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Focus & distractions by hour").font(.headline)
            Chart {
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(Color.primary.opacity(0.15))
                ForEach(r.hourlyBuckets) { b in
                    BarMark(
                        x: .value("Hour", b.hour),
                        y: .value("Focus min", Double(b.focusSeconds) / 60.0)
                    )
                    .foregroundStyle(.orange)
                    BarMark(
                        x: .value("Hour", b.hour),
                        y: .value("Distract min", -Double(b.distractSeconds) / 60.0)
                    )
                    .foregroundStyle(.red.opacity(0.75))
                }
            }
            .chartXAxis {
                AxisMarks(values: [0, 4, 8, 12, 16, 20]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let hour = value.as(Int.self) {
                            Text(TimeFormat.shortHour(hour))
                        }
                    }
                }
            }
            .frame(height: 165)
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private func switchRiverCard(_ r: StatsReport) -> some View {
        let edges = Array(r.switchEdges.sorted { $0.count > $1.count }.prefix(12))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Switch river (top transitions)").font(.headline)
                Spacer()
                Text("Most shifted from: \(r.mostShiftedFrom) · to: \(r.mostShiftedTo)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if edges.isEmpty {
                HoltEmptyState(symbol: "arrow.left.arrow.right", title: "No app transitions recorded in this range")
            } else {
                Canvas { context, size in
                    drawSwitchRiver(context: &context, size: size, edges: edges)
                }
                .frame(height: 200)
            }
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private func breakdownsRow(_ r: StatsReport) -> some View {
        HStack(alignment: .top, spacing: 14) {
            usageCard(title: "Top apps", items: r.topApps, empty: "No app usage yet.")
            usageCard(title: "Least used apps", items: r.leastApps, empty: "No minor apps yet.")
            usageCard(title: "Top websites", items: r.topSites, empty: "No website usage yet.")
        }
    }

    private func usageCard(title: String, items: [UsageBreakdownItem], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            if items.isEmpty {
                Text(empty).font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(items.prefix(6)) { item in
                    HStack {
                        Circle()
                            .fill(item.category == "productive" ? Color.green : (item.category == "distracting" ? Color.red : Color.gray))
                            .frame(width: 6, height: 6)
                        Text(item.name).font(.caption).lineLimit(1)
                        Spacer()
                        Text(TimeFormat.duration(TimeInterval(item.totalSeconds)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .holtSurface(cornerRadius: 16)
    }

    private func creativeSection(_ r: StatsReport) -> some View {
        let distractMin = Double(r.totalDistractSeconds) / 60.0
        let equivSessions = String(format: "%.1f", distractMin / 25.0)
        let equivFilms = String(format: "%.1f", distractMin / 110.0)
        let everestStr = String(format: "%.2f", r.everestProgress)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Time exchange rate").font(.headline)
                    Text("\(Int(distractMin)) min of distractions = \(equivSessions) focus sessions = \(equivFilms) feature films.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .holtSurface(cornerRadius: 16)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Mountain log").font(.headline)
                    Text("\(r.mountainElevationMeters) m climbed · Everest ×\(everestStr)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .holtSurface(cornerRadius: 16)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 10)], spacing: 10) {
                creativeCard("Best focus hour", value: r.cards.bestFocusHour, symbol: "clock.badge.checkmark")
                creativeCard("Most dangerous app", value: r.cards.mostDangerousApp, symbol: "flame")
                creativeCard("Longest streak", value: "\(r.cards.longestStreakDays) days", symbol: "calendar.badge.checkmark")
                creativeCard("Fastest derailment", value: r.cards.fastestDerailment, symbol: "bolt.slash")
                creativeCard("Top time sink", value: r.cards.topTimeSink, symbol: "hourglass")
                creativeCard("Avoidance champion", value: r.cards.avoidanceChampion, symbol: "arrow.uturn.right")
                creativeCard("Comeback day", value: r.cards.comebackDay, symbol: "arrow.up.right")
            }
        }
    }

    private func creativeCard(_ title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .holtSurface(cornerRadius: 12)
    }

    private func legendDot(_ label: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).foregroundStyle(.secondary)
        }
    }

    private func buildHeatmapCells(_ rollups: [DailyRollupRecord]) -> [HeatCell] {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 1 // Matches `weekdayOrder` starting with Sunday
        guard let firstKey = rollups.first?.day,
              let rangeStart = HoltDay.date(fromKey: firstKey, calendar: cal) else {
            return []
        }

        let values: [Double] = rollups.map { r in
            switch heatmapMetric {
            case .focusMinutes: Double(r.focusSec) / 60.0
            case .sessionsDone: Double(r.sessionsDone)
            case .tasksDone: Double(r.tasksDone)
            case .focusScore: Double(r.focusScore)
            case .distractMinutes: Double(r.distractSec) / 60.0
            }
        }
        let maxVal = max(1.0, values.max() ?? 1.0)
        let tint: Color = heatmapMetric == .distractMinutes ? .red : .orange

        return zip(rollups, values).compactMap { r, val in
            guard let d = HoltDay.date(fromKey: r.day, calendar: cal) else { return nil }
            let wdIndex = max(1, min(7, cal.component(.weekday, from: d))) - 1
            let week = TimeFormat.heatmapWeekIndex(day: d, rangeStart: rangeStart, calendar: cal)
            let intensity = min(1.0, val / maxVal)
            let color = val <= 0 ? Color.secondary.opacity(0.14) : tint.opacity(0.22 + 0.78 * intensity)
            return HeatCell(id: r.day, weekdayLabel: weekdayOrder[wdIndex], week: week, color: color)
        }
    }

    private func reload() {
        let bounds = StatsQuery.dayBounds(
            preset: preset,
            customFrom: HoltDay.key(for: customFrom),
            customTo: HoltDay.key(for: customTo)
        )
        _ = try? model.rollupEngine.recomputeDay(HoltDay.key(for: .now))
        report = try? model.statsQuery.report(fromDay: bounds.from, toDay: bounds.to, tone: model.toneBand)
    }
}

private func drawRibbon(context: inout GraphicsContext, size: CGSize, segments: [RibbonSegment]) {
    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.secondary.opacity(0.14)))
    for seg in segments {
        let x0 = (seg.startMinute / 1440.0) * size.width
        let x1 = (seg.endMinute / 1440.0) * size.width
        let rect = CGRect(x: x0, y: 0, width: max(2, x1 - x0), height: size.height)
        let color: Color
        switch seg.kind {
        case .work: color = .orange
        case .break: color = .teal
        case .idle: color = .gray
        case .distracted: color = .red
        }
        context.fill(Path(rect), with: .color(color.opacity(0.85)))
    }
}

private func drawSwitchRiver(context: inout GraphicsContext, size: CGSize, edges: [SwitchEdge]) {
    let topSources = Array(Set(edges.map(\.fromApp))).sorted().prefix(8)
    let topTargets = Array(Set(edges.map(\.toApp))).sorted().prefix(8)
    let sources = Array(topSources)
    let targets = Array(topTargets)
    guard !sources.isEmpty, !targets.isEmpty else { return }

    let leftX: CGFloat = 136
    let rightX: CGFloat = size.width - 136
    let maxCount = max(1, edges.map(\.count).max() ?? 1)

    func yPos(index: Int, total: Int) -> CGFloat {
        let step = size.height / CGFloat(total + 1)
        return step * CGFloat(index + 1)
    }

    for edge in edges {
        guard let si = sources.firstIndex(of: edge.fromApp),
              let ti = targets.firstIndex(of: edge.toApp) else { continue }
        let y0 = yPos(index: si, total: sources.count)
        let y1 = yPos(index: ti, total: targets.count)
        let midX = (leftX + rightX) / 2
        var path = Path()
        path.move(to: CGPoint(x: leftX, y: y0))
        path.addCurve(
            to: CGPoint(x: rightX, y: y1),
            control1: CGPoint(x: midX, y: y0),
            control2: CGPoint(x: midX, y: y1)
        )
        let width = 1.5 + 8.0 * (CGFloat(edge.count) / CGFloat(maxCount))
        context.stroke(path, with: .color(.orange.opacity(0.36)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    for (idx, name) in sources.enumerated() {
        let y = yPos(index: idx, total: sources.count)
        let total = edges.filter { $0.fromApp == name }.reduce(0) { $0 + $1.count }
        context.draw(
            Text("\(name) (\(total))").font(.caption2.weight(.medium)).foregroundStyle(.primary),
            at: CGPoint(x: 6, y: y),
            anchor: .leading
        )
    }
    for (idx, name) in targets.enumerated() {
        let y = yPos(index: idx, total: targets.count)
        let total = edges.filter { $0.toApp == name }.reduce(0) { $0 + $1.count }
        context.draw(
            Text("(\(total)) \(name)").font(.caption2.weight(.medium)).foregroundStyle(.primary),
            at: CGPoint(x: size.width - 6, y: y),
            anchor: .trailing
        )
    }
}
