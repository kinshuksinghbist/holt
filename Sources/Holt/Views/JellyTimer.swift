import AppKit
import HoltCore
import SwiftUI

/// Monitors local scroll-wheel events only while hovered over the jelly so scrolling adds/subtracts 1 min.
@MainActor
private final class JellyScrollMonitor {
    private var monitor: Any?
    private var accumulator: CGFloat = 0
    var isActive = false
    var onStep: ((Int) -> Void)?

    func setActive(_ active: Bool, onStep: @escaping (Int) -> Void) {
        self.isActive = active
        self.onStep = onStep
        if active {
            startIfNeeded()
        }
    }

    func stop() {
        isActive = false
        accumulator = 0
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func startIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 12
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isActive, event.window?.isVisible == true else { return false }
                self.accumulator += delta
                let threshold: CGFloat = 14
                var stepped = false
                while abs(self.accumulator) >= threshold {
                    let sign = self.accumulator > 0 ? 1 : -1
                    self.accumulator -= CGFloat(sign) * threshold
                    self.onStep?(sign)
                    stepped = true
                }
                return stepped || abs(delta) > 0.5
            }
            return handled ? nil : event
        }
    }
}

/// The jelly: shows the countdown, and when nothing is running you grab it and stretch it to
/// pick a session length — the further you pull, the longer the session. Ticks (sound +
/// trackpad haptic) at each step; let go to start. Scroll over it for ±1 min; Reduce Motion
/// swaps to a plain stepper ring.
struct JellyTimer: View {
    let model: AppModel
    let restRadius: CGFloat

    @State private var jelly: JellyBody
    @State private var lastFrame: Date?
    @State private var dragMinutes: Int?
    @State private var isHovered = false
    @State private var scrollMonitor = JellyScrollMonitor()
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel, restRadius: CGFloat) {
        self.model = model
        self.restRadius = restRadius
        _jelly = State(initialValue: JellyBody(count: 32, restRadius: Double(restRadius)))
    }

    private var maxVisualStretch: CGFloat { restRadius * 0.48 }
    private var side: CGFloat { (restRadius + maxVisualStretch) * 2 + 8 }

    /// Rest size: full while idle, shrinking toward 74% as the session runs out.
    private var targetRadius: Double {
        let r = Double(restRadius)
        switch model.state.phase {
        case .running, .paused: return r * (0.74 + 0.26 * model.remainingFraction)
        case .idle, .ready: return r
        }
    }

    var body: some View {
        let animating = !reduceMotion && (dragMinutes != nil || !jelly.isSettled)

        ZStack {
            if reduceMotion && model.canSetDuration {
                reduceMotionRing
            }

            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !animating)) { timeline in
                canvas
                    .onChange(of: timeline.date) { _, date in advance(to: date) }
            }
            .frame(width: side, height: side)
            .overlay { label }
            .contentShape(Circle().inset(by: max(0, maxVisualStretch - 2)))
            .gesture(drag)

            if reduceMotion && model.canSetDuration {
                reduceMotionButtons
            }
        }
        .frame(width: side, height: side)
        .onHover { hovering in
            isHovered = hovering
            updateScrollMonitor()
        }
        .onChange(of: model.canSetDuration) { _, _ in
            updateScrollMonitor()
        }
        .onDisappear { scrollMonitor.stop() }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.upArrow) { step(by: 1) }
        .onKeyPress(.rightArrow) { step(by: 1) }
        .onKeyPress(.downArrow) { step(by: -1) }
        .onKeyPress(.leftArrow) { step(by: -1) }
        .onAppear {
            jelly.restRadius = targetRadius
            jelly.settle()
        }
        .onChange(of: targetRadius) { _, radius in
            jelly.restRadius = radius
            if reduceMotion { jelly.settle() }
        }
        .task(id: model.isPausedSession) {
            while model.isPausedSession, !reduceMotion, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.4))
                if model.isPausedSession, !Task.isCancelled {
                    jelly.wobble(strength: 20)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(model.canSetDuration ? "Session length" : "Time left")
        .accessibilityValue(TimeFormat.clock(model.displayedSeconds))
        .accessibilityHint(model.canSetDuration ? "Adjust to change the length, activate to start" : "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.adjustPending(bySteps: 1)
            case .decrement: model.adjustPending(bySteps: -1)
            @unknown default: break
            }
        }
        .accessibilityAction { model.startUpcoming() }
    }

    // MARK: Drawing

    private var canvas: some View {
        let center = Double(side / 2)
        let outline = jelly.outline(centerX: center, centerY: center).map { CGPoint(x: $0.x, y: $0.y) }
        let tint = model.animationMode.tint
        let showDialTicks = model.canSetDuration && (dragMinutes != nil || isHovered)
        let tickRadius = Double(restRadius + 10)
        let guideRadius = Double(restRadius + 8)
        let remainingFraction = Double(model.remainingFraction)

        return Canvas { context, _ in
            // Subtle radial dial ticks while hovering/stretching
            if showDialTicks {
                let tickCount = 24
                for i in 0..<tickCount {
                    let angle = (Double(i) / Double(tickCount)) * 2 * .pi - .pi / 2
                    let inner = tickRadius
                    let outer = tickRadius + (i % 6 == 0 ? 7.0 : 4.0)
                    var tick = Path()
                    tick.move(to: CGPoint(x: center + cos(angle) * inner, y: center + sin(angle) * inner))
                    tick.addLine(to: CGPoint(x: center + cos(angle) * outer, y: center + sin(angle) * outer))
                    context.stroke(tick, with: .color(tint.opacity(i % 6 == 0 ? 0.55 : 0.25)), lineWidth: i % 6 == 0 ? 1.5 : 1)
                }
            } else if !model.canSetDuration {
                // Faint elapsed/remaining guide ring behind running jelly
                let ringRect = CGRect(
                    x: center - guideRadius,
                    y: center - guideRadius,
                    width: guideRadius * 2,
                    height: guideRadius * 2
                )
                context.stroke(Path(ellipseIn: ringRect), with: .color(tint.opacity(0.14)), lineWidth: 2.5)
                var arc = Path()
                arc.addArc(
                    center: CGPoint(x: center, y: center),
                    radius: guideRadius,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + 360 * remainingFraction),
                    clockwise: false
                )
                context.stroke(arc, with: .color(tint.opacity(0.65)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }

            let path = smoothClosedPath(through: outline)
            let bounds = path.boundingRect

            context.drawLayer { layer in
                layer.addFilter(.shadow(color: tint.opacity(0.32), radius: dragMinutes != nil ? 16 : 10, x: 0, y: 5))
                layer.fill(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [tint.opacity(0.98), tint.opacity(0.64)]),
                        startPoint: CGPoint(x: bounds.minX, y: bounds.minY),
                        endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY)
                    )
                )
            }

            context.stroke(path, with: .color(.white.opacity(0.42)), lineWidth: 1.5)
            let gloss = CGRect(
                x: bounds.minX + bounds.width * 0.22,
                y: bounds.minY + bounds.height * 0.13,
                width: bounds.width * 0.30,
                height: bounds.height * 0.15
            )
            context.fill(Path(ellipseIn: gloss), with: .color(.white.opacity(0.28)))
        }
    }

    private var label: some View {
        let seconds = dragMinutes.map { TimeInterval($0 * 60) } ?? model.displayedSeconds
        return VStack(spacing: 2) {
            Text(TimeFormat.clock(seconds))
                .font(.system(size: restRadius * 0.40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            if model.canSetDuration {
                Text(dragMinutes != nil ? "release to start" : (isHovered ? "drag or scroll ±1m" : "stretch me"))
                    .font(.system(size: max(9, restRadius * 0.145), weight: .medium))
                    .opacity(0.88)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .allowsHitTesting(false)
    }

    private var reduceMotionRing: some View {
        let tint = model.animationMode.tint
        let minutes = Double(Int(model.displayedSeconds / 60))
        let fraction = CGFloat(min(1.0, max(0.05, minutes / Double(AppSettings.workRange.upperBound))))
        return ZStack {
            Circle()
                .stroke(tint.opacity(0.18), lineWidth: 5)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: (restRadius + 10) * 2, height: (restRadius + 10) * 2)
        .allowsHitTesting(false)
    }

    private var reduceMotionButtons: some View {
        HStack {
            Button {
                model.adjustPending(bySteps: -1)
                Feedback.step(haptics: false, settings: model.settings)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Decrease duration")

            Spacer()

            Button {
                model.adjustPending(bySteps: 1)
                Feedback.step(haptics: false, settings: model.settings)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Increase duration")
        }
        .frame(width: side - 4)
    }

    // MARK: Interaction

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                focused = true
                guard model.canSetDuration else { return }
                let dx = Double(value.location.x - side / 2)
                let dy = Double(value.location.y - side / 2)
                let stretch = (dx * dx + dy * dy).squareRoot() - Double(restRadius)
                guard stretch > 0 else {
                    jelly.pull = nil
                    dragMinutes = nil
                    return
                }
                let minutes = JellyDial.minutes(forStretch: stretch)
                if minutes != dragMinutes {
                    dragMinutes = minutes
                    Feedback.step(haptics: model.settings.jellyHaptics, settings: model.settings)
                }
                jelly.pull = JellyPull(
                    angle: atan2(dy, dx),
                    distance: Double(restRadius) + JellyDial.rubberBand(stretch, limit: Double(maxVisualStretch))
                )
                if reduceMotion { jelly.settle() }
            }
            .onEnded { value in
                let chosen = dragMinutes
                let moved = hypot(value.translation.width, value.translation.height)
                jelly.pull = nil
                dragMinutes = nil
                if reduceMotion { jelly.settle() } else { jelly.wobble(strength: 65) }
                guard model.canSetDuration else { return }
                if let chosen {
                    Sounds.playRelease(settings: model.settings)
                    model.start(minutes: chosen)
                } else if moved < 4 {
                    model.startUpcoming()
                }
            }
    }

    private func step(by delta: Int) -> KeyPress.Result {
        guard model.canSetDuration else { return .ignored }
        model.adjustPending(bySteps: delta)
        Feedback.step(haptics: false, settings: model.settings)
        if !reduceMotion { jelly.wobble(strength: 24) }
        return .handled
    }

    private func updateScrollMonitor() {
        scrollMonitor.setActive(isHovered && model.canSetDuration) { delta in
            model.adjustPendingMinutes(by: delta)
            Feedback.step(haptics: false, settings: model.settings)
            if !reduceMotion { jelly.wobble(strength: 12) }
        }
    }

    private func advance(to date: Date) {
        let dt = lastFrame.map { date.timeIntervalSince($0) } ?? (1.0 / 60.0)
        lastFrame = date
        if reduceMotion {
            jelly.settle()
            return
        }
        jelly.step(by: dt)
    }
}

/// Closed Catmull-Rom spline through the points, as cubic Béziers.
private func smoothClosedPath(through points: [CGPoint]) -> Path {
    var path = Path()
    let n = points.count
    guard n > 2 else { return path }
    path.move(to: points[0])
    for i in 0..<n {
        let p0 = points[(i + n - 1) % n]
        let p1 = points[i]
        let p2 = points[(i + 1) % n]
        let p3 = points[(i + 2) % n]
        let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
        let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
        path.addCurve(to: p2, control1: c1, control2: c2)
    }
    path.closeSubpath()
    return path
}
