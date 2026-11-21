import SwiftUI

// MARK: - Scenario Color Palettes

struct StreamPalette: Sendable {
    let base: Color
    let primary: Color
    let secondary: Color
    let highlight: Color

    /// Scenario 1: Charger connected, battery idle / at charge limit (Cool Sky / Azure Blue)
    static let chargerHold = StreamPalette(
        base: Color(red: 0.14, green: 0.34, blue: 0.72),
        primary: Color(red: 0.22, green: 0.52, blue: 0.96),
        secondary: Color(red: 0.24, green: 0.74, blue: 0.98),
        highlight: Color(red: 0.62, green: 0.88, blue: 1.00)
    )

    /// Scenario 2: On battery / discharging (Warm Amber & Orange)
    static let discharging = StreamPalette(
        base: Color(red: 0.68, green: 0.36, blue: 0.06),
        primary: Color(red: 0.92, green: 0.54, blue: 0.10),
        secondary: Color(red: 0.98, green: 0.72, blue: 0.20),
        highlight: Color(red: 1.00, green: 0.88, blue: 0.52)
    )

    /// Scenario 3: Charging split (Unified Vibrant Emerald / Mint Green)
    static let charging = StreamPalette(
        base: Color(red: 0.06, green: 0.46, blue: 0.28),
        primary: Color(red: 0.14, green: 0.74, blue: 0.42),
        secondary: Color(red: 0.26, green: 0.86, blue: 0.56),
        highlight: Color(red: 0.64, green: 0.98, blue: 0.78)
    )

    /// Scenario 4: Underpowered charger merge (Unified Electric Indigo-Blue)
    static let underpowered = StreamPalette(
        base: Color(red: 0.18, green: 0.30, blue: 0.76),
        primary: Color(red: 0.28, green: 0.50, blue: 0.98),
        secondary: Color(red: 0.40, green: 0.68, blue: 1.00),
        highlight: Color(red: 0.74, green: 0.88, blue: 1.00)
    )

    /// Generates a C-infinity smooth bell-curve gradient using color-matched zero-alpha
    /// endpoints (avoiding muddy `.clear` interpolation and triangular Mach-band creases).
    static func smoothBellGradient(
        color: Color,
        peakOpacity: Double,
        exponent: Double = 2.2,
        steps: Int = 24
    ) -> Gradient {
        let stops: [Gradient.Stop] = (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let bell = pow(sin(t * .pi), exponent)
            return Gradient.Stop(color: color.opacity(peakOpacity * bell), location: t)
        }
        return Gradient(stops: stops)
    }
}

extension PowerScenario {
    var accentColor: Color {
        switch self {
        case .chargerHold: Color(red: 0.26, green: 0.58, blue: 0.98)
        case .discharging: Color(red: 0.96, green: 0.60, blue: 0.14)
        case .charging: Color(red: 0.20, green: 0.80, blue: 0.45)
        case .underpowered: Color(red: 0.34, green: 0.58, blue: 1.00)
        }
    }

    var palette: StreamPalette {
        switch self {
        case .chargerHold: .chargerHold
        case .discharging: .discharging
        case .charging: .charging
        case .underpowered: .underpowered
        }
    }

    var barPalette: StreamPalette { palette }
}

// MARK: - Side Node Card

struct PowerNodeCard: View {
    let symbol: String
    let iconColor: Color
    let totalWatts: Double?
    let helpText: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(iconColor)
                .shadow(color: iconColor.opacity(colorScheme == .dark ? 0.32 : 0.14), radius: 4, y: 1)

            if let totalWatts {
                Text(formattedTotal(totalWatts))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.numericText(value: totalWatts))
                    .animation(.snappy(duration: 0.25), value: totalWatts)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(nodeBackground)
        .overlay(nodeBorder)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .help(helpText)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    private var nodeBackground: some View {
        ZStack {
            if colorScheme == .dark {
                Color.white.opacity(0.065)
                LinearGradient(
                    colors: [
                        iconColor.opacity(0.09),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                Color.white.opacity(0.82)
                LinearGradient(
                    colors: [
                        iconColor.opacity(0.09),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    private var nodeBorder: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color.white.opacity(0.15), Color.white.opacity(0.04)]
                        : [Color.black.opacity(0.08), Color.black.opacity(0.04)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
    }

    private func formattedTotal(_ watts: Double) -> String {
        "\(Int(watts.rounded()))W"
    }

    private var accessibilityDescription: String {
        if let totalWatts {
            return "\(helpText), \(Int(totalWatts.rounded())) watts"
        }
        return helpText
    }
}
