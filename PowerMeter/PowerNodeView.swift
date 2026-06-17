import SwiftUI

// MARK: - Flow Row

struct FlowRowView: View {
    let sourceSymbol: String
    let sourceColor: Color
    let destinationSymbol: String
    let destinationColor: Color
    let watts: Double?
    let streamColor: Color
    let isActive: Bool
    let isReversed: Bool
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            // Source icon
            flowIcon(symbol: sourceSymbol, color: sourceColor)

            // Energy line + info
            VStack(spacing: 5) {
                EnergyLineView(
                    color: streamColor,
                    watts: watts ?? 0,
                    isActive: isActive,
                    isReversed: isReversed
                )

                HStack {
                    Text(label)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)

                    Spacer()

                    Text(formattedWatts)
                        .font(.system(.body, design: .rounded, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isActive ? .primary : .secondary)
                        .contentTransition(.numericText(value: watts ?? 0))
                        .animation(.snappy(duration: 0.3), value: watts)
                }
            }

            // Destination icon
            flowIcon(symbol: destinationSymbol, color: destinationColor)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func flowIcon(symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(color.opacity(0.08), in: Circle())
    }

    private var formattedWatts: String {
        guard let watts else { return "— W" }
        return watts.formatted(.number.precision(.fractionLength(1))) + " W"
    }
}
