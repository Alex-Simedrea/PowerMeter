import SwiftUI

// MARK: - Battery Bar

struct BatteryBarView: View {
    let percentage: Int?
    let flowDirection: BatteryFlowDirection
    let isChargerConnected: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            // Track
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.quaternary.opacity(0.3))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.06), lineWidth: 0.5)
                }

            // Animated fill
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fillGradient)
                    .frame(width: max(0, geo.size.width * normalizedPercentage))
                    .padding(3)
            }

            // Content overlay
            HStack {
                HStack(spacing: 5) {
                    if isChargerConnected {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(fillColor)
                    }

                    Image(systemName: batteryIcon)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)

                    if flowDirection == .charging {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary.opacity(0.6))
                    } else if flowDirection == .discharging {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary.opacity(0.6))
                    }
                }

                Spacer()

                Text(percentageText)
                    .font(.system(.callout, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText(value: Double(percentage ?? 0)))
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 36)
        .animation(.smooth(duration: 0.8), value: percentage)
    }

    private var normalizedPercentage: Double {
        guard let percentage else { return 0 }
        return Double(max(0, min(100, percentage))) / 100.0
    }

    private var percentageText: String {
        guard let percentage else { return "—%" }
        return "\(percentage)%"
    }

    private var fillColor: Color {
        switch flowDirection {
        case .charging: .green
        case .discharging: .orange
        case .idle: isChargerConnected ? .blue : .secondary
        }
    }

    private var fillGradient: LinearGradient {
        LinearGradient(
            colors: [fillColor.opacity(0.7), fillColor.opacity(0.45)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var batteryIcon: String {
        switch flowDirection {
        case .charging: "battery.100percent.bolt"
        case .discharging, .idle: "battery.100percent"
        }
    }
}
