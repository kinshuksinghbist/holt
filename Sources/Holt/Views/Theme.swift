import SwiftUI

extension AnimationMode {
    /// Accent colour per mode, shared across the hero, jelly, mascot, and floating pill.
    var tint: Color {
        switch self {
        case .work: .orange
        case .rest: .teal
        case .paused: .yellow
        case .idle: .indigo
        }
    }

    var symbol: String {
        switch self {
        case .work: "flame.fill"
        case .rest: "cup.and.saucer.fill"
        case .paused: "pause.fill"
        case .idle: "scope"
        }
    }

    var label: String {
        switch self {
        case .work: "Focusing"
        case .rest: "Break"
        case .paused: "Paused"
        case .idle: "Ready"
        }
    }
}

extension View {
    /// Liquid Glass on macOS 26, translucent material before that.
    /// Reserve for elevated/focal surfaces (floating pill, hero card, popover, floating banners).
    @ViewBuilder
    func holtGlass(cornerRadius: CGFloat) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.ultraThinMaterial, in: .rect(cornerRadius: cornerRadius))
        }
    }

    /// Quiet recessed surface card with a 1 px hairline border.
    /// Use inside windows/sheets instead of nesting glass-on-glass.
    func holtSurface(cornerRadius: CGFloat, highlighted: Bool = false, tint: Color = .accentColor) -> some View {
        self
            .background(
                highlighted ? tint.opacity(0.08) : Color.primary.opacity(0.032),
                in: RoundedRectangle(cornerRadius: cornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        highlighted ? tint.opacity(0.28) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            )
    }
}

extension Color {
    /// Parses `#RRGGBB` / `RRGGBB` list colors cleanly, falling back to indigo.
    init(holtHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        if Scanner(string: cleaned).scanHexInt64(&value), cleaned.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
        } else {
            self = .indigo
        }
    }
}

/// Borderless icon button with consistent hit target, tooltip, and accessibility label.
struct IconButton: View {
    let symbol: String
    let help: String
    var tint: Color = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Compact section header with optional trailing accessory.
struct HoltSectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Calm, centred empty state inside recessed surfaces.
struct HoltEmptyState: View {
    let symbol: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
    }
}
