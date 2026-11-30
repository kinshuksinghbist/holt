import AppKit
import HoltCore
import Observation
import SwiftUI

/// Optional / auto-fallback floating Liquid Glass timer pill.
/// Lives anywhere on screen (top-left by default) so Holt never depends solely on
/// the right-hand menu bar tray next to the clock.
@MainActor
final class FloatingPillController: NSObject, NSPopoverDelegate {
    static let shared = FloatingPillController()

    private static let originDefaultsKey = "holt.floatingPillOrigin"

    private final class FloatingPillPanel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }
    }

    private var panel: FloatingPillPanel?
    private var hostingView: NSHostingView<FloatingPillView>?
    private let popover = NSPopover()
    private weak var model: AppModel?
    private var isObserving = false
    private(set) var isShown = false
    private var forceShowForPanel = false

    func install(model: AppModel) {
        self.model = model
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: PanelView(model: model, closePanel: { [weak self] in
                self?.closePopover()
            })
        )
        observeModel()
        syncVisibility()
    }

    func syncVisibility() {
        guard let model else { return }
        let shouldShow: Bool
        if forceShowForPanel {
            shouldShow = true
        } else {
            switch model.settings.floatingTimerMode {
            case .always:
                shouldShow = true
            case .off:
                shouldShow = false
            case .automatic:
                shouldShow = model.menuBarVisibility != .visible
            }
        }

        model.isFloatingPillShown = shouldShow
        if shouldShow {
            showPanel()
        } else {
            closePopover()
            panel?.orderOut(nil)
            isShown = false
        }
    }

    func togglePopover() {
        if popover.isShown {
            closePopover()
            return
        }
        showPanel()
        guard let panel, let anchor = panel.contentView else { return }
        let screen = panel.screen ?? NSScreen.main
        let midScreenY = screen?.visibleFrame.midY ?? 450
        let edge: NSRectEdge = panel.frame.midY < midScreenY ? .maxY : .minY
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: edge)
        popover.contentViewController?.view.window?.makeKey()
        NSApp.activate()
    }

    func showAndOpenPopover() {
        if let model, model.settings.floatingTimerMode == .off {
            forceShowForPanel = true
        }
        syncVisibility()
        if !popover.isShown {
            togglePopover()
        }
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
        if forceShowForPanel {
            forceShowForPanel = false
            syncVisibility()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if forceShowForPanel {
            forceShowForPanel = false
            syncVisibility()
        }
    }

    func resetPosition() {
        UserDefaults.standard.removeObject(forKey: Self.originDefaultsKey)
        guard let panel else { return }
        let origin = clampedOrigin(defaultOrigin(for: panel.frame.size), size: panel.frame.size)
        panel.setFrameOrigin(origin)
        saveOrigin(origin)
    }

    // MARK: - Private

    private func showPanel() {
        guard let model else { return }
        if panel == nil {
            createPanel(model: model)
        }
        updatePanelSize(preserveTopLeft: true)
        guard let panel else { return }
        if !isShown {
            let origin = initialOrigin(for: panel.frame.size)
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
        isShown = true
    }

    private func createPanel(model: AppModel) {
        let view = FloatingPillView(
            model: model,
            currentOrigin: { [weak self] in self?.panel?.frame.origin },
            moveOrigin: { [weak self] dx, dy, startOrigin in
                self?.movePanel(from: startOrigin, dx: dx, dy: dy)
            },
            saveOrigin: { [weak self] in
                guard let origin = self?.panel?.frame.origin else { return }
                self?.saveOrigin(origin)
            },
            togglePopover: { [weak self] in
                self?.togglePopover()
            },
            resetPosition: { [weak self] in
                self?.resetPosition()
            }
        )

        let hosting = NSHostingView(rootView: view)
        let size = normalizedSize(hosting.fittingSize)
        hosting.frame = NSRect(origin: .zero, size: size)

        let p = FloatingPillPanel(
            contentRect: NSRect(origin: initialOrigin(for: size), size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isMovable = false
        p.contentView = hosting

        self.hostingView = hosting
        self.panel = p
    }

    private func updatePanelSize(preserveTopLeft: Bool) {
        guard let panel, let hosting = hostingView else { return }
        let newSize = normalizedSize(hosting.fittingSize)
        let oldFrame = panel.frame
        var newOrigin = oldFrame.origin
        if preserveTopLeft && oldFrame.height > 1 {
            newOrigin.y += oldFrame.height - newSize.height
        }
        let clamped = clampedOrigin(newOrigin, size: newSize)
        hosting.frame = NSRect(origin: .zero, size: newSize)
        panel.setFrame(NSRect(origin: clamped, size: newSize), display: true)
    }

    private func normalizedSize(_ size: CGSize) -> CGSize {
        CGSize(width: max(ceil(size.width), 92), height: max(ceil(size.height), 34))
    }

    private func movePanel(from startOrigin: CGPoint, dx: CGFloat, dy: CGFloat) {
        guard let panel else { return }
        let target = CGPoint(x: startOrigin.x + dx, y: startOrigin.y + dy)
        panel.setFrameOrigin(clampedOrigin(target, size: panel.frame.size))
    }

    private func initialOrigin(for size: CGSize) -> CGPoint {
        if let saved = UserDefaults.standard.array(forKey: Self.originDefaultsKey) as? [Double],
           saved.count == 2 {
            return clampedOrigin(CGPoint(x: saved[0], y: saved[1]), size: size)
        }
        return clampedOrigin(defaultOrigin(for: size), size: size)
    }

    private func defaultOrigin(for size: CGSize) -> CGPoint {
        let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        return CGPoint(x: visible.minX + 18, y: visible.maxY - size.height - 10)
    }

    private func clampedOrigin(_ origin: CGPoint, size: CGSize) -> CGPoint {
        let probe = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(probe) }) ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return origin }
        let inset: CGFloat = 8
        let minX = visible.minX + inset
        let maxX = max(minX, visible.maxX - size.width - inset)
        let minY = visible.minY + inset
        let maxY = max(minY, visible.maxY - size.height - inset)
        return CGPoint(
            x: min(max(origin.x, minX), maxX),
            y: min(max(origin.y, minY), maxY)
        )
    }

    private func saveOrigin(_ origin: CGPoint) {
        UserDefaults.standard.set([Double(origin.x), Double(origin.y)], forKey: Self.originDefaultsKey)
    }

    private func observeModel() {
        guard !isObserving else { return }
        isObserving = true
        scheduleNextObservation()
    }

    private func scheduleNextObservation() {
        guard let model else {
            isObserving = false
            return
        }
        withObservationTracking {
            _ = model.menuBarSymbol
            _ = model.menuBarTitle
            _ = model.menuBarVisibility
            _ = model.settings.floatingTimerMode
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.syncVisibility()
                self.scheduleNextObservation()
                if self.isShown {
                    try? await Task.sleep(for: .milliseconds(20))
                    self.updatePanelSize(preserveTopLeft: true)
                }
            }
        }
    }
}

private struct FloatingPillView: View {
    let model: AppModel
    let currentOrigin: @MainActor () -> CGPoint?
    let moveOrigin: @MainActor (CGFloat, CGFloat, CGPoint) -> Void
    let saveOrigin: @MainActor () -> Void
    let togglePopover: @MainActor () -> Void
    let resetPosition: @MainActor () -> Void

    @State private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    @State private var isHovering = false

    private var hasActiveSession: Bool {
        switch model.state.phase {
        case .running, .paused: true
        case .idle, .ready: false
        }
    }

    var body: some View {
        let tint = model.animationMode.tint
        HStack(spacing: 8) {
            ZStack {
                if hasActiveSession {
                    Circle()
                        .stroke(tint.opacity(0.22), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: CGFloat(max(0.06, model.remainingFraction)))
                        .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: model.menuBarSymbol)
                    .font(.system(size: hasActiveSession ? 9 : 11, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 20, height: 20)

            Text(model.menuBarTitle.isEmpty ? "Holt" : model.menuBarTitle)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.numericText())

            Button {
                model.toggleStartPauseFromHotkey()
            } label: {
                Image(systemName: quickActionSymbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 21, height: 21)
                    .background(tint.opacity(isHovering ? 0.24 : 0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .help(quickActionHelp)
            .accessibilityLabel(quickActionHelp)
        }
        .padding(.leading, 9)
        .padding(.trailing, 7)
        .padding(.vertical, 6)
        .holtGlass(cornerRadius: 17)
        .overlay(
            RoundedRectangle(cornerRadius: 17)
                .strokeBorder(tint.opacity(isHovering ? 0.45 : 0.25), lineWidth: 1)
        )
        .fixedSize()
        .contentShape(RoundedRectangle(cornerRadius: 17))
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture {
            togglePopover()
        }
        .gesture(
            DragGesture(minimumDistance: 5, coordinateSpace: .global)
                .onChanged { _ in
                    let mouse = NSEvent.mouseLocation
                    if let dragStart {
                        moveOrigin(mouse.x - dragStart.mouse.x, mouse.y - dragStart.mouse.y, dragStart.origin)
                    } else if let origin = currentOrigin() {
                        dragStart = (mouse, origin)
                    }
                }
                .onEnded { _ in
                    dragStart = nil
                    saveOrigin()
                }
        )
        .contextMenu {
            Button("Open Quick Panel") { togglePopover() }
            Button("Open Holt Window") { model.showMainWindow() }
            Button("Settings…") { model.openWindow(WindowID.settings) }
            Divider()
            Picker("Floating Pill", selection: Binding(
                get: { model.settings.floatingTimerMode },
                set: { model.setFloatingTimerMode($0) }
            )) {
                ForEach(FloatingTimerMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            Button("Move to Top-Left") { resetPosition() }
        }
        .help("\(model.modeTitle) — Click for quick panel, drag anywhere to move")
    }

    private var quickActionSymbol: String {
        switch model.state.phase {
        case .running(.work, _, _, _): "pause.fill"
        case .running: "forward.end.fill"
        case .idle, .ready, .paused: "play.fill"
        }
    }

    private var quickActionHelp: String {
        switch model.state.phase {
        case .running(.work, _, _, _): "Pause work"
        case .running: "End break"
        case .paused: "Resume"
        case .idle, .ready: "Start session"
        }
    }
}
