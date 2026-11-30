import RiveRuntime
import SwiftUI

/// Mascot animation layer driven by `progress` (0 -> 1) and `mode` (work, rest, paused, idle).
/// Uses the Rive runtime when `holt_mascot.riv` is bundled, falling back to `ClimbView`.
struct MascotAnimationView: View {
    let progress: Double
    let mode: AnimationMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion, HoltResources.bundle.url(forResource: "holt_mascot", withExtension: "riv") != nil {
            RiveMascotLayer(progress: progress, mode: mode)
                .accessibilityLabel(accessibilityDescription)
        } else {
            ClimbView(progress: progress, mode: mode, reduceMotion: reduceMotion)
                .accessibilityLabel(accessibilityDescription)
        }
    }

    private var accessibilityDescription: String {
        switch mode {
        case .idle: "Mascot at base camp, idle"
        case .work: "Mascot climbing mountain, \(Int(progress * 100)) percent complete"
        case .paused: "Mascot paused mid-climb at \(Int(progress * 100)) percent"
        case .rest: "Mascot relaxing during break"
        }
    }
}

private struct RiveMascotLayer: View {
    let progress: Double
    let mode: AnimationMode
    @StateObject private var riveModel = RiveViewModel(
        fileName: "holt_mascot",
        extension: ".riv",
        in: HoltResources.bundle,
        stateMachineName: "HoltStateMachine"
    )

    var body: some View {
        riveModel.view()
            .onAppear { syncInputs() }
            .onChange(of: progress) { _, _ in syncInputs() }
            .onChange(of: mode) { _, _ in syncInputs() }
    }

    private func syncInputs() {
        riveModel.setInput("progress", value: progress * 100.0)
        let modeCode: Double
        switch mode {
        case .idle: modeCode = 0
        case .work: modeCode = 1
        case .rest: modeCode = 2
        case .paused: modeCode = 3
        }
        riveModel.setInput("mode", value: modeCode)
    }
}

/// Built-in alpine illustration: atmospheric sky matching the current mode, distant ridge,
/// snow-capped summit, treeline, climber ascending with lantern/pack, camp rest scene,
/// paused foot-tap, and summit flag on completion.
struct ClimbView: View {
    let progress: Double
    let mode: AnimationMode
    let reduceMotion: Bool

    var body: some View {
        let p = min(1, max(0, progress))
        let m = mode
        let tint: SwiftUI.Color = mode.tint
        let paused = reduceMotion || (mode != .rest && mode != .paused && mode != .work)
        let interval = mode == .work ? 1.0 / 12.0 : 1.0 / 24.0

        return TimelineView(.animation(minimumInterval: interval, paused: paused)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                drawAlpineScene(
                    context: &context,
                    size: size,
                    progress: p,
                    mode: m,
                    tint: tint,
                    phase: reduceMotion ? 0 : phase
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private func drawAlpineScene(
    context: inout GraphicsContext,
    size: CGSize,
    progress: Double,
    mode: AnimationMode,
    tint: SwiftUI.Color,
    phase: Double
) {
    let w = size.width
    let h = size.height
    let rect = CGRect(origin: .zero, size: size)

    // Atmospheric sky gradient
    let skyTop = tint.opacity(mode == .idle ? 0.14 : 0.22)
    let skyBottom = tint.opacity(0.03)
    context.fill(
        Path(rect),
        with: .linearGradient(
            Gradient(colors: [skyTop, skyBottom]),
            startPoint: CGPoint(x: w * 0.5, y: 0),
            endPoint: CGPoint(x: w * 0.5, y: h)
        )
    )

    // Drifting ambient cloud / moon aura
    if mode != .rest {
        let drift = CGFloat(sin(phase * 0.35)) * 6
        let cloudRect = CGRect(x: w * 0.14 + drift, y: h * 0.16, width: w * 0.16, height: h * 0.12)
        context.fill(Path(ellipseIn: cloudRect), with: .color(.white.opacity(0.16)))
        let cloudRect2 = CGRect(x: w * 0.72 - drift * 0.7, y: h * 0.20, width: w * 0.14, height: h * 0.10)
        context.fill(Path(ellipseIn: cloudRect2), with: .color(.white.opacity(0.12)))
    }

    // Distant ridge behind the main peak
    var distant = Path()
    distant.move(to: CGPoint(x: 0, y: h))
    distant.addLine(to: CGPoint(x: w * 0.22, y: h * 0.44))
    distant.addLine(to: CGPoint(x: w * 0.42, y: h * 0.68))
    distant.addLine(to: CGPoint(x: w * 0.78, y: h * 0.36))
    distant.addLine(to: CGPoint(x: w, y: h * 0.62))
    distant.addLine(to: CGPoint(x: w, y: h))
    distant.closeSubpath()
    context.fill(distant, with: .color(SwiftUI.Color.secondary.opacity(0.10)))

    // Main mountain geometry
    let foot = CGPoint(x: w * 0.08, y: h * 0.96)
    let peak = CGPoint(x: w * 0.55, y: h * 0.16)
    let shoulder = CGPoint(x: w * 0.74, y: h * 0.56)
    let rightBase = CGPoint(x: w * 0.94, y: h * 0.96)

    var mountain = Path()
    mountain.move(to: foot)
    mountain.addLine(to: peak)
    mountain.addLine(to: shoulder)
    mountain.addLine(to: rightBase)
    mountain.closeSubpath()
    context.fill(
        mountain,
        with: .linearGradient(
            Gradient(colors: [
                SwiftUI.Color.primary.opacity(0.16),
                SwiftUI.Color.primary.opacity(0.06),
            ]),
            startPoint: peak,
            endPoint: CGPoint(x: peak.x, y: h)
        )
    )

    // Snow cap
    let capLeft = lerp(peak, foot, 0.26)
    let capRight = lerp(peak, shoulder, 0.42)
    var snow = Path()
    snow.move(to: peak)
    snow.addLine(to: capLeft)
    snow.addLine(to: CGPoint(x: peak.x - w * 0.03, y: capLeft.y + 4))
    snow.addLine(to: CGPoint(x: peak.x + w * 0.04, y: capLeft.y + 1))
    snow.addLine(to: capRight)
    snow.closeSubpath()
    context.fill(snow, with: .color(SwiftUI.Color.white.opacity(0.50)))

    // Foreground base-camp pines
    let pines: [(CGFloat, CGFloat)] = [(0.06, 0.16), (0.10, 0.21), (0.87, 0.18), (0.91, 0.14)]
    for (fx, fh) in pines {
        let bx = w * fx
        let by = h * 0.98
        var tree = Path()
        tree.move(to: CGPoint(x: bx, y: by - h * fh))
        tree.addLine(to: CGPoint(x: bx - 5, y: by))
        tree.addLine(to: CGPoint(x: bx + 5, y: by))
        tree.closeSubpath()
        context.fill(tree, with: .color(SwiftUI.Color.primary.opacity(0.14)))
    }

    // Break sun + mascot lounging
    if mode == .rest {
        let sunR = min(h * 0.30, 32)
        let pulse = CGFloat(1.0 + 0.07 * sin(phase * 2.2))
        let sunCenter = CGPoint(x: w * 0.80, y: h * 0.26)
        let haloRect = CGRect(
            x: sunCenter.x - sunR * pulse * 0.85,
            y: sunCenter.y - sunR * pulse * 0.85,
            width: sunR * pulse * 1.7,
            height: sunR * pulse * 1.7
        )
        context.fill(Path(ellipseIn: haloRect), with: .color(.orange.opacity(0.16)))
        let sunRect = CGRect(
            x: sunCenter.x - sunR * 0.5,
            y: sunCenter.y - sunR * 0.5,
            width: sunR,
            height: sunR
        )
        context.fill(Path(ellipseIn: sunRect), with: .color(.orange.opacity(0.88)))

        let chillPos = CGPoint(x: w * 0.78, y: h * 0.82 + CGFloat(1.8 * sin(phase * 2.6)))
        drawMascotFigure(context: &context, at: chillPos, tint: tint, lanternGlow: false)
        return
    }

    // Ridge climb path & climber position
    let climbing = mode == .work || mode == .paused
    let activeProgress = climbing ? CGFloat(progress) : 0
    let base = lerp(foot, peak, 0.12)
    let climber = lerp(foot, peak, 0.12 + 0.88 * activeProgress)

    var plannedTrail = Path()
    plannedTrail.move(to: base)
    plannedTrail.addLine(to: peak)
    context.stroke(
        plannedTrail,
        with: .color(SwiftUI.Color.primary.opacity(0.12)),
        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4])
    )

    var climbedTrail = Path()
    climbedTrail.move(to: base)
    climbedTrail.addLine(to: climber)
    context.stroke(
        climbedTrail,
        with: .color(tint.opacity(0.9)),
        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
    )

    let bobY: CGFloat
    switch mode {
    case .paused:
        bobY = CGFloat(abs(sin(phase * 5.0)) * 2.4)
    case .work:
        bobY = CGFloat(abs(sin(phase * 4.0)) * 1.2)
    case .idle, .rest:
        bobY = 0
    }
    let pos = CGPoint(x: climber.x, y: climber.y - bobY)
    drawMascotFigure(context: &context, at: pos, tint: tint, lanternGlow: mode == .work)

    // Summit flag at completion
    if activeProgress >= 0.999 {
        var pole = Path()
        pole.move(to: peak)
        pole.addLine(to: CGPoint(x: peak.x, y: peak.y - 16))
        context.stroke(pole, with: .color(SwiftUI.Color.primary.opacity(0.85)), lineWidth: 1.75)

        let wave = CGFloat(sin(phase * 4.0) * 1.5)
        var flag = Path()
        flag.move(to: CGPoint(x: peak.x, y: peak.y - 16))
        flag.addLine(to: CGPoint(x: peak.x + 13, y: peak.y - 13 + wave))
        flag.addLine(to: CGPoint(x: peak.x, y: peak.y - 9))
        flag.closeSubpath()
        context.fill(flag, with: .color(.red))
    }
}

private func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}

private func drawMascotFigure(
    context: inout GraphicsContext,
    at point: CGPoint,
    tint: SwiftUI.Color,
    lanternGlow: Bool
) {
    if lanternGlow {
        let glowRect = CGRect(x: point.x - 11, y: point.y - 11, width: 22, height: 22)
        context.fill(Path(ellipseIn: glowRect), with: .color(tint.opacity(0.24)))
    }
    // Tiny backpack
    let pack = CGRect(x: point.x - 7, y: point.y - 4, width: 5, height: 8)
    context.fill(Path(roundedRect: pack, cornerRadius: 2), with: .color(tint.opacity(0.65)))
    // Climber body
    let body = CGRect(x: point.x - 4.5, y: point.y - 6, width: 9, height: 11)
    context.fill(Path(roundedRect: body, cornerRadius: 4.5), with: .color(tint))
    // Head highlight
    let head = CGRect(x: point.x - 3.5, y: point.y - 11.5, width: 7, height: 7)
    context.fill(Path(ellipseIn: head), with: .color(.white.opacity(0.9)))
    context.stroke(Path(ellipseIn: head), with: .color(tint), lineWidth: 1.5)
}
