import HoltCore
import SwiftUI

/// Timer hero shared by the popover panel and main focus workspace.
struct TimerHero: View {
    let model: AppModel
    let compact: Bool

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            HStack(spacing: 8) {
                ModeChip(title: model.modeTitle, mode: model.animationMode)
                Spacer(minLength: 4)
                if !compact {
                    HeroTaskMenu(model: model)
                }
            }

            MascotAnimationView(progress: model.progress, mode: model.animationMode)
                .frame(height: compact ? 58 : 88)

            JellyTimer(model: model, restRadius: compact ? 44 : 66)

            ActionButtons(model: model, compact: compact)
        }
        .padding(compact ? 12 : 16)
        .frame(maxWidth: .infinity)
        .holtGlass(cornerRadius: 20)
        .animation(.snappy, value: model.animationMode)
    }
}

struct ModeChip: View {
    let title: String
    let mode: AnimationMode

    var body: some View {
        Label(title, systemImage: mode.symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(mode.tint.opacity(0.16), in: Capsule())
            .foregroundStyle(mode.tint)
            .contentTransition(.opacity)
    }
}

/// Compact inline task selector pill inside Hero (or Panel) so you always see what you're focusing on.
struct HeroTaskMenu: View {
    let model: AppModel

    var body: some View {
        Menu {
            Button("No specific task") { model.selectedTaskId = nil }
            Divider()
            if model.undoneTodayTasks.isEmpty {
                Text("No pending todos today")
            } else {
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
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "target")
                    .font(.caption2)
                Text(model.selectedTask?.title ?? "Pick task")
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(model.selectedTask == nil ? .secondary : .primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 180, alignment: .trailing)
        .accessibilityLabel("Current task")
    }
}

/// The controls for the current state, from `SessionState.availableActions`.
struct ActionButtons: View {
    let model: AppModel
    let compact: Bool

    var body: some View {
        HStack(spacing: 8) {
            ForEach(model.state.availableActions, id: \.self) { action in
                button(for: action)
            }
        }
        .controlSize(compact ? .regular : .large)
    }

    @ViewBuilder
    private func button(for action: SessionAction) -> some View {
        let title = Voice.label(for: action, tone: model.toneBand)
        switch action {
        case .startWork, .startNext, .resume:
            Button(title) { start(action) }
                .buttonStyle(.borderedProminent)
                .tint(model.animationMode == .paused ? AnimationMode.work.tint : model.animationMode.tint)
                .keyboardShortcut(.defaultAction)
        case .endSession:
            Button(title, role: .destructive) { model.perform(action) }
                .buttonStyle(.bordered)
        default:
            Button(title) { model.perform(action) }
                .buttonStyle(.bordered)
        }
    }

    private func start(_ action: SessionAction) {
        if action == .resume {
            model.perform(.resume)
        } else {
            model.startUpcoming()
        }
    }
}

struct ToneSlider: View {
    @Bindable var model: AppModel
    var compact: Bool = false

    var body: some View {
        VStack(spacing: compact ? 3 : 5) {
            HStack {
                Text("Holt's tone")
                    .font(.caption.weight(.medium))
                Spacer()
                Text(model.toneBand.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(toneTint)
                    .contentTransition(.opacity)
            }
            Slider(value: $model.tone, in: 0...1)
                .onChange(of: model.tone) { model.saveTone() }
            if !compact {
                HStack {
                    Text("Polite")
                    Spacer()
                    Text("Punchy")
                    Spacer()
                    Text("Strict")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Holt's tone, \(model.toneBand.title)")
    }

    private var toneTint: Color {
        switch model.toneBand {
        case .polite: .teal
        case .punchy: .orange
        case .strict: .red
        }
    }
}

/// Holt's latest line, styled on a recessed surface so it never nests glass-on-glass.
struct HoltQuote: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("H")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.orange)
                .frame(width: 18, height: 18)
                .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
        }
        .padding(10)
        .holtSurface(cornerRadius: 12)
        .animation(.easeInOut(duration: 0.25), value: text)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Holt says: \(text)")
    }
}
