import AppKit
import HoltCore
import SwiftUI

/// Menu bar / floating pill popover panel: today's snapshot, compact hero, active task,
/// quick todo capture, tone adjustment, and Holt's latest line.
struct PanelView: View {
    let model: AppModel
    var closePanel: (@MainActor () -> Void)? = nil
    @State private var quickTitle = ""
    @State private var sessionNoteText = ""

    var body: some View {
        VStack(spacing: 10) {
            header

            if model.settings.showCoachMarks && model.settings.hasCompletedOnboarding {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text("Stretch or scroll the jelly to set minutes, or press \(model.settings.startPauseHotkey.displayString).")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Got it") { model.dismissCoachMarks() }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .holtSurface(cornerRadius: 10)
            }

            TimerHero(model: model, compact: true)

            taskPickerRow

            if model.pendingSessionNoteId != nil {
                sessionNoteBanner
            }

            quickAddRow

            ToneSlider(model: model, compact: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .holtSurface(cornerRadius: 12)

            if let line = model.lastLine {
                HoltQuote(text: line)
            }

            footer
        }
        .padding(14)
        .frame(width: 348)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Holt")
                        .font(.headline)
                    if model.isQuietSnoozed {
                        Text("QUIET 1H")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.indigo.opacity(0.18), in: Capsule())
                            .foregroundStyle(.indigo)
                    }
                }
                Text(model.todaySummaryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            IconButton(
                symbol: model.isQuietSnoozed ? "moon.zzz.fill" : "moon.zzz",
                help: model.isQuietSnoozed ? "End quiet hour" : "Holt, quiet for 1 h",
                tint: model.isQuietSnoozed ? .indigo : .primary
            ) {
                model.toggleSnoozeAllOneHour()
            }
            IconButton(symbol: "gearshape", help: "Settings") { open(WindowID.settings) }
            IconButton(symbol: "macwindow", help: "Open Holt") { open(WindowID.main) }
        }
    }

    private var taskPickerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "target")
                .foregroundStyle(model.selectedTask == nil ? Color.secondary : model.animationMode.tint)
                .font(.caption)
            Menu {
                Button("No task") { model.selectedTaskId = nil }
                Divider()
                ForEach(model.undoneTodayTasks) { task in
                    Button {
                        model.selectedTaskId = task.id
                    } label: {
                        HStack {
                            Text(task.title)
                            if task.id == model.selectedTask?.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    Text(model.selectedTask?.title ?? "Pick a task for this session")
                        .font(.caption)
                        .lineLimit(1)
                        .foregroundStyle(model.selectedTask == nil ? .secondary : .primary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .holtSurface(cornerRadius: 9, highlighted: model.selectedTask != nil, tint: model.animationMode.tint)
            }
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Current task")
        }
    }

    private var sessionNoteBanner: some View {
        HStack(spacing: 6) {
            TextField("What did you get done?", text: $sessionNoteText)
                .textFieldStyle(.plain)
                .font(.caption)
                .onSubmit { submitNote() }
            Button("Save") { submitNote() }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            Button {
                model.dismissSessionNotePrompt()
                sessionNoteText = ""
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .holtSurface(cornerRadius: 10, highlighted: true, tint: .orange)
    }

    private var quickAddRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("Quick add todo…", text: $quickTitle)
                .textFieldStyle(.plain)
                .font(.caption)
                .onSubmit { addQuick() }
            if !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button("Add") { addQuick() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .holtSurface(cornerRadius: 10)
    }

    private var footer: some View {
        HStack {
            Text(model.sessionHint)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
                .keyboardShortcut("q")
        }
    }

    private func addQuick() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.quickAddTask(title: trimmed)
        quickTitle = ""
    }

    private func submitNote() {
        model.submitSessionNote(sessionNoteText)
        sessionNoteText = ""
    }

    private func open(_ id: String) {
        closePanel?()
        model.openWindow(id)
    }
}
