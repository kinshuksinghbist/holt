import HoltCore
import SwiftUI

struct TodayView: View {
    @Bindable var model: AppModel
    @Binding var focusQuickAdd: Bool

    @State private var selectedListId: Int64? = nil
    @State private var quickTitle = ""
    @State private var quickPriority = 0
    @State private var quickRecurrence: TaskRecurrence = .none
    @State private var quickListId: Int64? = nil
    @State private var showNewList = false
    @State private var newListName = ""
    @State private var newListIcon = "folder.fill"
    @State private var newListColor = "#6366F1"
    @State private var skipTarget: TaskItem?
    @State private var skipReason = ""
    @State private var editingTask: TaskItem?
    @State private var sessionNoteText = ""
    @State private var showFinishedTasks = false
    @State private var hoveredTaskId: Int64?
    @FocusState private var quickAddFocused: Bool

    private let paletteHexes = ["#6366F1", "#F97316", "#14B8A6", "#EC4899", "#EAB308", "#3B82F6"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            listFilterBar
            quickAddCard

            if model.pendingSessionNoteId != nil {
                sessionNoteBanner
            }

            tasksSection
            scratchpadCard

            if !model.sessionNotes.isEmpty {
                sessionLogCard
            }

            HoltFeed(lines: model.feed)
        }
        .onChange(of: focusQuickAdd) { _, newValue in
            if newValue {
                quickAddFocused = true
                focusQuickAdd = false
            }
        }
        .sheet(item: $skipTarget) { task in
            skipSheet(for: task)
        }
        .sheet(item: $editingTask) { task in
            EditTaskSheet(task: task, lists: model.lists) { updated in
                model.updateTask(updated)
            }
        }
        .popover(isPresented: $showNewList) {
            newListPopover
        }
    }

    // MARK: - List Filter Bar

    private var listFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                listChip(
                    id: nil,
                    title: "All",
                    symbol: "tray.2.fill",
                    colorHex: "#64748B",
                    count: model.todayTasks.filter { !$0.taskStatus.isTerminal }.count,
                    useSymbol: true
                )
                ForEach(model.lists) { list in
                    let pendingCount = model.todayTasks.filter { $0.listId == list.id && !$0.taskStatus.isTerminal }.count
                    listChip(
                        id: list.id,
                        title: list.name,
                        symbol: list.icon ?? "list.bullet",
                        colorHex: list.color ?? "#6366F1",
                        count: pendingCount,
                        useSymbol: false
                    )
                }
                Button {
                    showNewList = true
                } label: {
                    Label("New list", systemImage: "plus")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .background(Color.primary.opacity(0.04), in: Capsule())
            }
        }
    }

    private func listChip(
        id: Int64?,
        title: String,
        symbol: String,
        colorHex: String,
        count: Int,
        useSymbol: Bool
    ) -> some View {
        let isSelected = selectedListId == id
        let chipColor = Color(holtHex: colorHex)
        return Button {
            selectedListId = id
        } label: {
            HStack(spacing: 6) {
                if useSymbol {
                    Image(systemName: symbol)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                } else {
                    Circle()
                        .fill(chipColor)
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                if count > 0 {
                    Text("\(count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                isSelected ? chipColor.opacity(0.16) : Color.primary.opacity(0.05),
                in: Capsule()
            )
            .overlay(
                Capsule().strokeBorder(isSelected ? chipColor.opacity(0.35) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Spacious Two-Line Quick Add Composer

    private var quickAddCard: some View {
        let activeListId = quickListId ?? selectedListId ?? model.lists.first?.id ?? Int64(1)
        let activeList = model.lists.first { $0.id == activeListId }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                TextField("Add a todo for today (⌘N)…", text: $quickTitle)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($quickAddFocused)
                    .onSubmit { submitQuickAdd() }

                Button("Add") { submitQuickAdd() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(model.lists) { list in
                        Button {
                            quickListId = list.id
                        } label: {
                            HStack {
                                Text(list.name)
                                if list.id == activeListId { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(holtHex: activeList?.color ?? "#6366F1"))
                            .frame(width: 7, height: 7)
                        Text(activeList?.name ?? "List")
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                }
                .buttonStyle(.plain)
                .menuIndicator(.hidden)

                Menu {
                    Button("Normal") { quickPriority = 0 }
                    Button("Medium") { quickPriority = 1 }
                    Button("High") { quickPriority = 2 }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "flag.fill")
                            .font(.caption2)
                            .foregroundStyle(quickPriority == 2 ? .red : (quickPriority == 1 ? .orange : .secondary))
                        Text(quickPriority == 2 ? "High" : (quickPriority == 1 ? "Medium" : "Normal"))
                    }
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                }
                .buttonStyle(.plain)
                .menuIndicator(.hidden)

                Menu {
                    ForEach(TaskRecurrence.allCases, id: \.self) { rec in
                        Button {
                            quickRecurrence = rec
                        } label: {
                            HStack {
                                Text(rec.title)
                                if rec == quickRecurrence { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "repeat")
                            .font(.caption2)
                            .foregroundStyle(quickRecurrence == .none ? Color.secondary : Color.accentColor)
                        Text(quickRecurrence.title)
                    }
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                }
                .buttonStyle(.plain)
                .menuIndicator(.hidden)

                Spacer()
                Text("Press ↩ to save")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .holtSurface(cornerRadius: 14)
    }

    // MARK: - Session Note Banner

    private var sessionNoteBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "note.text")
                .foregroundStyle(.orange)
            TextField("Session finished — what did you accomplish?", text: $sessionNoteText)
                .textFieldStyle(.plain)
                .font(.callout)
                .onSubmit {
                    model.submitSessionNote(sessionNoteText)
                    sessionNoteText = ""
                }
            Button("Save note") {
                model.submitSessionNote(sessionNoteText)
                sessionNoteText = ""
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            Button {
                model.dismissSessionNotePrompt()
                sessionNoteText = ""
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .padding(12)
        .holtSurface(cornerRadius: 12, highlighted: true, tint: .orange)
    }

    // MARK: - Tasks Section (Active vs Finished)

    private var filteredTasks: [TaskItem] {
        guard let selectedListId else { return model.todayTasks }
        return model.todayTasks.filter { $0.listId == selectedListId }
    }

    private var activeTasks: [TaskItem] {
        filteredTasks.filter { !$0.taskStatus.isTerminal }
    }

    private var finishedTasks: [TaskItem] {
        filteredTasks.filter { $0.taskStatus.isTerminal }
    }

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if filteredTasks.isEmpty {
                HoltEmptyState(
                    symbol: "checklist",
                    title: "Nothing queued here yet",
                    subtitle: "Add a todo above or hit ⌘N to get moving."
                )
                .holtSurface(cornerRadius: 16)
            } else {
                if activeTasks.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("All clear for this list")
                                .font(.callout.weight(.semibold))
                            Text("\(finishedTasks.count) finished today.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .holtSurface(cornerRadius: 14, highlighted: true, tint: .green)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(activeTasks.enumerated()), id: \.element.id) { index, task in
                            if index > 0 {
                                Divider().padding(.leading, 40)
                            }
                            taskRow(task)
                        }
                    }
                    .holtSurface(cornerRadius: 16)
                }

                if !finishedTasks.isEmpty {
                    DisclosureGroup(
                        isExpanded: Binding(
                            get: { showFinishedTasks || activeTasks.isEmpty },
                            set: { showFinishedTasks = $0 }
                        )
                    ) {
                        VStack(spacing: 0) {
                            ForEach(Array(finishedTasks.enumerated()), id: \.element.id) { index, task in
                                if index > 0 {
                                    Divider().padding(.leading, 40)
                                }
                                taskRow(task)
                            }
                        }
                        .holtSurface(cornerRadius: 14)
                        .padding(.top, 6)
                    } label: {
                        Text("Finished & skipped (\(finishedTasks.count))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func taskRow(_ task: TaskItem) -> some View {
        let rootId = task.rootId ?? task.id ?? 0
        let meta = model.chainMeta[rootId]
        let list = model.lists.first(where: { $0.id == task.listId })
        let isSelected = model.selectedTask?.id == task.id && !task.taskStatus.isTerminal
        let isHovered = hoveredTaskId == task.id

        return HStack(alignment: .top, spacing: 10) {
            Button {
                let next: TaskStatus = task.taskStatus == .done ? .todo : .done
                if let id = task.id { model.setTaskStatus(taskId: id, status: next) }
            } label: {
                Image(systemName: statusSymbol(task.taskStatus))
                    .foregroundStyle(statusColor(task.taskStatus))
                    .font(.system(size: 18))
            }
            .buttonStyle(.plain)
            .padding(.top, 1)
            .accessibilityLabel("Toggle done for \(task.title)")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(.callout.weight(.medium))
                        .strikethrough(task.taskStatus == .done || task.taskStatus == .abandoned)
                        .foregroundStyle(task.taskStatus.isTerminal ? .secondary : .primary)

                    if task.priority > 0 {
                        Text(task.priority == 2 ? "High" : "Med")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background((task.priority == 2 ? Color.red : Color.orange).opacity(0.16), in: Capsule())
                            .foregroundStyle(task.priority == 2 ? .red : .orange)
                    }

                    if isSelected {
                        Text(task.taskStatus == .doing ? "Focusing" : "Up next")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                }

                HStack(spacing: 8) {
                    if let list {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(holtHex: list.color ?? "#6366F1"))
                                .frame(width: 6, height: 6)
                            Text(list.name)
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                    if let meta, meta.daysCarried > 0 {
                        Text("carried \(meta.daysCarried)d")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if let meta, meta.skipCount > 0 {
                        Text("skipped \(meta.skipCount)×")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                    if let meta, meta.focusSeconds > 0 {
                        Label(TimeFormat.duration(TimeInterval(meta.focusSeconds)), systemImage: "clock")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if task.taskRecurrence != .none {
                        Label(task.taskRecurrence.title, systemImage: "repeat")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let reason = task.skipReason, !reason.isEmpty {
                        Text("— \(reason)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()

            HStack(spacing: 6) {
                if !task.taskStatus.isTerminal && (isHovered || isSelected) {
                    if task.taskStatus != .doing {
                        Button("Do now") {
                            if let id = task.id {
                                model.setTaskStatus(taskId: id, status: .doing)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }

                    Button("Skip") {
                        skipReason = ""
                        skipTarget = task
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                Menu {
                    Button("Edit…") { editingTask = task }
                    if !task.taskStatus.isTerminal {
                        Button("Target for Next Session") { model.selectedTaskId = task.id }
                    }
                    if task.taskStatus != .todo {
                        Button("Mark Todo") {
                            if let id = task.id { model.setTaskStatus(taskId: id, status: .todo) }
                        }
                    }
                    if !task.taskStatus.isTerminal {
                        Button("Skip…") {
                            skipReason = ""
                            skipTarget = task
                        }
                    }
                    if task.taskStatus != .abandoned {
                        Button("Abandon") {
                            if let id = task.id { model.setTaskStatus(taskId: id, status: .abandoned) }
                        }
                    }
                    Divider()
                    Button("Delete", role: .destructive) {
                        if let id = task.id { model.deleteTask(id: id) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 24)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(isSelected ? Color.accentColor.opacity(0.05) : (isHovered ? Color.primary.opacity(0.025) : .clear))
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                hoveredTaskId = task.id
            } else if hoveredTaskId == task.id {
                hoveredTaskId = nil
            }
        }
        .onTapGesture {
            if !task.taskStatus.isTerminal {
                model.selectedTaskId = task.id
            }
        }
    }

    // MARK: - Scratchpad & Session Log

    private var scratchpadCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HoltSectionTitle(title: "Today's scratchpad")
                Spacer()
                Text("Auto-saved")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            ZStack(alignment: .topLeading) {
                if model.dayNote.isEmpty {
                    Text("Jot today's priorities, blockers, or context for Holt…")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(
                    get: { model.dayNote },
                    set: { model.saveDayNote($0) }
                ))
                .font(.callout)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(6)
            }
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(14)
        .holtSurface(cornerRadius: 16)
    }

    private var sessionLogCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Session log").font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(model.sessionNotes.prefix(6)) { note in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Date(timeIntervalSince1970: TimeInterval(note.createdAt)), style: .time)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .frame(width: 52, alignment: .leading)
                        Text(note.body)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .holtSurface(cornerRadius: 16)
    }

    // MARK: - Helpers & Sheets

    private func submitQuickAdd() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let targetList = quickListId ?? selectedListId ?? model.lists.first?.id
        model.quickAddTask(
            title: trimmed,
            listId: targetList,
            priority: quickPriority,
            recurrence: quickRecurrence
        )
        quickTitle = ""
        quickPriority = 0
        quickRecurrence = .none
    }

    private func skipSheet(for task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Skip '\(task.title)'")
                .font(.headline)
            TextField("Why are you skipping it? (Holt remembers)", text: $skipReason)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { skipTarget = nil }
                Button("Skip task") {
                    if let id = task.id {
                        model.setTaskStatus(taskId: id, status: .skipped, skipReason: skipReason.isEmpty ? nil : skipReason)
                    }
                    skipTarget = nil
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 380)
    }

    private var newListPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New list").font(.headline)
            TextField("List name", text: $newListName)
                .textFieldStyle(.roundedBorder)
            HStack(spacing: 8) {
                ForEach(paletteHexes, id: \.self) { hex in
                    Button {
                        newListColor = hex
                    } label: {
                        Circle()
                            .fill(Color(holtHex: hex))
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle()
                                    .strokeBorder(.white, lineWidth: newListColor == hex ? 2 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            Picker("Icon", selection: $newListIcon) {
                Label("Folder", systemImage: "folder.fill").tag("folder.fill")
                Label("Briefcase", systemImage: "briefcase.fill").tag("briefcase.fill")
                Label("Book", systemImage: "book.fill").tag("book.fill")
                Label("Star", systemImage: "star.fill").tag("star.fill")
                Label("Wrench", systemImage: "wrench.fill").tag("wrench.fill")
            }
            HStack {
                Spacer()
                Button("Cancel") { showNewList = false }
                Button("Create") {
                    model.createList(name: newListName, color: newListColor, icon: newListIcon)
                    newListName = ""
                    showNewList = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(newListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 260)
    }

    private func statusSymbol(_ status: TaskStatus) -> String {
        switch status {
        case .todo: "circle"
        case .doing: "circle.inset.filled"
        case .done: "checkmark.circle.fill"
        case .skipped: "arrow.uturn.right.circle"
        case .abandoned: "xmark.circle"
        }
    }

    private func statusColor(_ status: TaskStatus) -> Color {
        switch status {
        case .todo: .secondary
        case .doing: .orange
        case .done: .green
        case .skipped: .yellow
        case .abandoned: .red
        }
    }
}

private struct EditTaskSheet: View {
    @State var task: TaskItem
    let lists: [TaskList]
    let onSave: (TaskItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit task").font(.headline)
            TextField("Title", text: $task.title)
                .textFieldStyle(.roundedBorder)
            TextField("Notes", text: Binding(
                get: { task.notes ?? "" },
                set: { task.notes = $0.isEmpty ? nil : $0 }
            ))
            .textFieldStyle(.roundedBorder)
            TextField("Link (URL or file path)", text: Binding(
                get: { task.link ?? "" },
                set: { task.link = $0.isEmpty ? nil : $0 }
            ))
            .textFieldStyle(.roundedBorder)
            HStack {
                Picker("List", selection: Binding(
                    get: { task.listId ?? lists.first?.id ?? Int64(1) },
                    set: { task.listId = $0 }
                )) {
                    ForEach(lists) { list in
                        Text(list.name).tag(list.id ?? Int64(0))
                    }
                }
                Picker("Priority", selection: $task.priority) {
                    Text("Normal").tag(0)
                    Text("Medium").tag(1)
                    Text("High").tag(2)
                }
                Picker("Repeat", selection: Binding(
                    get: { task.taskRecurrence },
                    set: { task.taskRecurrence = $0 }
                )) {
                    ForEach(TaskRecurrence.allCases, id: \.self) { rec in
                        Text(rec.title).tag(rec)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    onSave(task)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 460)
    }
}
