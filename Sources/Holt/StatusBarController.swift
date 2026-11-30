import AppKit
import HoltCore
import Observation
import SwiftUI

/// AppKit status bar item + popover hosting `PanelView`.
/// Used instead of SwiftUI `MenuBarExtra` so the menu bar icon stays reliably visible on macOS 26+.
@MainActor
final class StatusBarController: NSObject {
    static let shared = StatusBarController()

    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private weak var model: AppModel?
    private var isObserving = false
    private var windowObservers: [NSObjectProtocol] = []
    private var visibilityTask: Task<Void, Never>?

    func install(model: AppModel) {
        self.model = model
        guard statusItem == nil else {
            updateAppearance()
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "HoltStatusItem"
        item.isVisible = true
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
        }
        statusItem = item

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: PanelView(model: model, closePanel: { [weak self] in
                self?.closePopover()
            })
        )

        updateAppearance()
        observeModel()
        observeWindowPlacement(for: item)
        scheduleVisibilityChecks()

        let frame = item.button?.window?.frame.integral ?? .zero
        Diagnostics.log("statusItem installed: visible=\(item.isVisible) windowFrame=\(frame)")
    }

    func refreshAppearance() {
        updateAppearance()
        evaluateVisibility(reason: "settings")
    }

    func togglePopoverFromCommand() {
        togglePopover(nil)
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate()
        }
    }

    private func observeWindowPlacement(for item: NSStatusItem) {
        for observer in windowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowObservers.removeAll()

        let nc = NotificationCenter.default
        let screenObs = nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateVisibility(reason: "screensChanged")
            }
        }
        windowObservers.append(screenObs)

        if let window = item.button?.window {
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeOcclusionStateNotification] {
                let obs = nc.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.evaluateVisibility(reason: "windowLayout")
                    }
                }
                windowObservers.append(obs)
            }
        }
    }

    private func scheduleVisibilityChecks() {
        visibilityTask?.cancel()
        visibilityTask = Task { @MainActor [weak self] in
            // Allow macOS ControlCenter XPC placement to settle before declaring hidden.
            try? await Task.sleep(for: .milliseconds(700))
            self?.evaluateVisibility(reason: "startup-0.7s")
            try? await Task.sleep(for: .seconds(1.5))
            self?.evaluateVisibility(reason: "startup-2.2s")
        }
    }

    private func evaluateVisibility(reason: String) {
        guard let model else { return }
        if windowObservers.count <= 1, let item = statusItem, item.button?.window != nil {
            observeWindowPlacement(for: item)
        }
        let rawFrame = statusItem?.button?.window?.frame
        let frame = rawFrame.map {
            MenuBarRect(minX: $0.minX, minY: $0.minY, width: $0.width, height: $0.height)
        }
        let screens = NSScreen.screens.map { screen in
            let rightRect: MenuBarRect?
            if let right = screen.auxiliaryTopRightArea, right.width > 0 {
                rightRect = MenuBarRect(minX: right.minX, minY: right.minY, width: right.width, height: right.height)
            } else {
                rightRect = nil
            }
            return MenuBarScreenMetrics(
                frame: MenuBarRect(
                    minX: screen.frame.minX,
                    minY: screen.frame.minY,
                    width: screen.frame.width,
                    height: screen.frame.height
                ),
                auxiliaryTopRight: rightRect,
                menuBarThickness: Double(NSStatusBar.system.thickness)
            )
        }
        let next = MenuBarVisibility.evaluate(
            statusItemEnabled: statusItem?.isVisible ?? false,
            windowFrame: frame,
            screens: screens
        )
        if model.menuBarVisibility != next {
            model.menuBarVisibility = next
            let loggedFrame = rawFrame?.integral ?? .zero
            Diagnostics.log("menuBarVisibility -> \(next.rawValue) (\(reason)) frame=\(loggedFrame)")
        }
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
            _ = model.settings.showMenuBarTimer
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updateAppearance()
                self.scheduleNextObservation()
            }
        }
    }

    private func updateAppearance() {
        guard let model, let button = statusItem?.button else { return }
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let image = NSImage(systemSymbolName: model.menuBarSymbol, accessibilityDescription: "Holt")?
            .withSymbolConfiguration(symbolConfig)
        image?.isTemplate = true
        button.image = image

        let title = model.settings.showMenuBarTimer ? model.menuBarTitle : ""
        if title.isEmpty {
            button.attributedTitle = NSAttributedString()
            button.imagePosition = .imageOnly
        } else {
            let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize(for: .regular) - 1, weight: .medium)
            let attrs: [NSAttributedString.Key: Any] = [.font: font]
            button.attributedTitle = NSAttributedString(string: " " + title, attributes: attrs)
            button.imagePosition = .imageLeading
        }
        button.toolTip = model.modeTitle
    }
}
