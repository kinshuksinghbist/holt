import Foundation

public struct MenuBarRect: Equatable, Sendable {
    public var minX: Double
    public var minY: Double
    public var width: Double
    public var height: Double

    public var maxX: Double { minX + width }
    public var maxY: Double { minY + height }

    public init(minX: Double, minY: Double, width: Double, height: Double) {
        self.minX = minX
        self.minY = minY
        self.width = width
        self.height = height
    }

    public func intersects(_ other: MenuBarRect) -> Bool {
        width > 0 && height > 0 && other.width > 0 && other.height > 0 &&
        minX < other.maxX && other.minX < maxX &&
        minY < other.maxY && other.minY < maxY
    }
}

public struct MenuBarScreenMetrics: Equatable, Sendable {
    public var frame: MenuBarRect
    public var auxiliaryTopRight: MenuBarRect?
    public var menuBarThickness: Double

    public init(frame: MenuBarRect, auxiliaryTopRight: MenuBarRect? = nil, menuBarThickness: Double = 24) {
        self.frame = frame
        self.auxiliaryTopRight = auxiliaryTopRight
        self.menuBarThickness = menuBarThickness
    }
}

/// Runtime placement of Holt's `NSStatusItem` on screen.
public enum MenuBarVisibility: String, Equatable, Sendable {
    case visible
    case hiddenOffScreen
    case clippedByNotch

    /// Evaluates whether the status bar window actually lies in the top menu bar region
    /// and clears any MacBook display notch.
    public static func evaluate(
        statusItemEnabled: Bool,
        windowFrame: MenuBarRect?,
        screens: [MenuBarScreenMetrics]
    ) -> MenuBarVisibility {
        guard statusItemEnabled, let windowFrame, windowFrame.width > 1, windowFrame.height > 1 else {
            return .hiddenOffScreen
        }

        let matchedScreen = screens.first { screen in
            let barHeight = max(screen.menuBarThickness, 44)
            let topBand = MenuBarRect(
                minX: screen.frame.minX,
                minY: screen.frame.maxY - barHeight - 8,
                width: screen.frame.width,
                height: barHeight + 16
            )
            return topBand.intersects(windowFrame)
        }

        guard let screen = matchedScreen else {
            return .hiddenOffScreen
        }

        if let rightArea = screen.auxiliaryTopRight, rightArea.width > 0, windowFrame.minX < rightArea.minX - 2 {
            return .clippedByNotch
        }

        return .visible
    }
}
