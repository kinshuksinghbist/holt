import HoltCore
import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case today = "Today"
    case history = "History"
    case stats = "Stats"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .today: "checklist"
        case .history: "calendar"
        case .stats: "chart.bar.xaxis"
        }
    }
}

/// Primary workspace: Focus + Today side-by-side so everything fits on one screen,
/// switching cleanly to full-canvas History & Stats with a compact live timer strip.
struct MainWindowView: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var tab: MainTab = .today
    @State private var focusQuickAdd = false

    var body: some View {
        Group {
            switch tab {
            case .today:
                todayWorkspace
            case .history:
                secondaryWorkspace {
                    HistoryView(model: model)
                }
            case .stats:
                secondaryWorkspace {
                    StatsView(model: model)
                }
            }
        }
        .frame(minWidth: 920, minHeight: 680)
        .onAppear {
            model.windowOpener = openWindow
            Diagnostics.log("main window appeared")
        }
        .sheet(isPresented: $model.isPlanSheetPresented) {
            PlanYourDaySheet(model: model)
        }
        .sheet(isPresented: $model.isOnboardingPresented) {
            OnboardingView(model: model)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $tab) {
                    ForEach(MainTab.allCases) { item in
                        Label(item.rawValue, systemImage: item.symbol).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 280)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    tab = .today
                    focusQuickAdd = true
                } label: {
                    Label("New Todo", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
                .help("Quick add todo (⌘N)")

                Button {
                    model.toggleQuickPanel()
                } label: {
                    Label("Quick Panel", systemImage: "timer")
                }
                .help("Toggle quick panel (\(model.settings.togglePanelHotkey.displayString))")

                Button {
                    model.openPlanYourDay()
                } label: {
                    Label("Plan Day", systemImage: "sun.horizon")
                }
                .help("Plan your day")

                Button {
                    model.openWindow(WindowID.settings)
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .keyboardShortcut(",", modifiers: .command)
                .help("Settings (⌘,)")
            }
        }
    }

    // MARK: - Today Focus Workspace (2-column, zero vertical slog)

    private var todayWorkspace: some View {
        HStack(alignment: .top, spacing: 20) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TimerHero(model: model, compact: false)
                    TodayCard(model: model)
                    ToneSlider(model: model)
                        .padding(14)
                        .holtSurface(cornerRadius: 16)
                    if let line = model.lastLine {
                        HoltQuote(text: line)
                    }
                }
                .padding(.vertical, 20)
                .padding(.leading, 22)
                .padding(.trailing, 4)
            }
            .frame(width: 372)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    statusBanners
                    TodayView(model: model, focusQuickAdd: $focusQuickAdd)
                }
                .padding(.vertical, 20)
                .padding(.leading, 2)
                .padding(.trailing, 22)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - History & Stats Full-Canvas Workspace

    private func secondaryWorkspace<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CompactSessionStrip(model: model) {
                    tab = .today
                }
                content()
            }
            .padding(22)
        }
    }

    @ViewBuilder
    private var statusBanners: some View {
        if model.menuBarVisibility != .visible {
            HStack(spacing: 12) {
                Image(systemName: "menubar.rectangle")
                    .font(.title3)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.menuBarVisibility == .clippedByNotch
                        ? "Menu bar icon crowded behind display notch"
                        : "Menu bar icon hidden by macOS")
                        .font(.callout.weight(.semibold))
                    Text(model.isFloatingPillShown
                        ? "Floating mini-timer is active so you don't need the tray next to the clock — drag it anywhere or press \(model.settings.togglePanelHotkey.displayString)."
                        : "Enable Holt under System Settings → Menu Bar → Allow in the Menu Bar, or enable the floating pill.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.settings.floatingTimerMode != .always {
                    Button("Always Use Pill") {
                        model.setFloatingTimerMode(.always)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                if model.menuBarVisibility == .hiddenOffScreen {
                    Button("Menu Bar Settings") {
                        model.openMenuBarSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .holtGlass(cornerRadius: 14)
        }

        if model.settings.showCoachMarks && model.settings.hasCompletedOnboarding {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.orange)
                Text("Tip: Stretch or scroll the jelly to set any duration, click the floating pill or tray icon anytime, or press \(model.settings.startPauseHotkey.displayString) globally.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Got it") { model.dismissCoachMarks() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .holtSurface(cornerRadius: 12)
        }
    }
}

/// Sleek single-line live session bar shown at the top of History and Stats tabs.
private struct CompactSessionStrip: View {
    let model: AppModel
    let jumpToFocus: () -> Void

    var body: some View {
        let tint = model.animationMode.tint
        HStack(spacing: 12) {
            Label(model.modeTitle, systemImage: model.animationMode.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(tint.opacity(0.16), in: Capsule())

            Text(TimeFormat.clock(model.displayedSeconds))
                .font(.title3.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText())

            if let task = model.selectedTask {
                Text("· \(task.title)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            ActionButtons(model: model, compact: true)

            Button("Focus View") {
                jumpToFocus()
            }
            .buttonStyle(.borderless)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .holtGlass(cornerRadius: 14)
    }
}

struct TodayCard: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Today")
                .font(.headline)
            HStack(spacing: 8) {
                StatTile(value: TimeFormat.duration(TimeInterval(model.todaySummary.focusSeconds)), label: "focused", symbol: "flame.fill", tint: .orange)
                StatTile(value: "\(model.todaySummary.sessionsCompleted)", label: "sessions", symbol: "checkmark.circle.fill", tint: .teal)
                StatTile(value: "\(model.todaySummary.tasksDone)/\(model.todaySummary.tasksPlanned)", label: "todos done", symbol: "checklist", tint: .indigo)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .holtSurface(cornerRadius: 16)
    }
}

struct StatTile: View {
    let value: String
    let label: String
    let symbol: String
    var tint: Color = .secondary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .font(.caption)
                .foregroundStyle(tint)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// Everything Holt has said this session of the app, newest first.
struct HoltFeed: View {
    let lines: [HoltLine]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Holt says").font(.headline)
                Spacer()
                if !lines.isEmpty {
                    Text("\(lines.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
            if lines.isEmpty {
                HoltEmptyState(
                    symbol: "text.bubble",
                    title: "All quiet so far",
                    subtitle: "Start a session and Holt will keep track."
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(lines.suffix(8).reversed()) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(line.date, style: .time)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                                .frame(width: 52, alignment: .leading)
                            Text(line.text)
                                .font(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .holtSurface(cornerRadius: 16)
        .animation(.easeInOut(duration: 0.25), value: lines)
    }
}
