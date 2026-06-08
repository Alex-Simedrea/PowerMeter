import AppKit
import SwiftUI

struct PowerFlowView: View {
    let snapshot: PowerSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if let errorMessage = snapshot.errorMessage {
                unavailableView(message: errorMessage)
            } else {
                flowView
                batteryStatus
            }

            Divider()

            HStack {
                Text("Updated \(snapshot.updatedAt, style: .time)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q")
            }
        }
        .padding(18)
        .frame(width: 430)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Power Flow")
                    .font(.headline)

                Text(snapshot.isChargerConnected ? "Charger connected" : "On battery power")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: snapshot.isChargerConnected ? "bolt.fill" : "battery.100percent")
                .font(.title2)
                .foregroundStyle(snapshot.isChargerConnected ? Color.yellow : Color.green)
                .accessibilityHidden(true)
        }
    }

    private var flowView: some View {
        HStack(spacing: 9) {
            PowerNodeView(
                title: "Charger",
                watts: snapshot.chargerWatts,
                symbol: "powerplug.fill",
                tint: snapshot.isChargerConnected ? .orange : .secondary,
                detail: snapshot.isChargerConnected ? "Input" : "Disconnected"
            )

            FlowArrowView(
                symbol: "arrow.right",
                isActive: snapshot.isChargerConnected
            )

            PowerNodeView(
                title: "Mac",
                watts: snapshot.computerWatts,
                symbol: "laptopcomputer",
                tint: .blue,
                detail: "Consumption"
            )

            FlowArrowView(
                symbol: batteryArrowSymbol,
                isActive: snapshot.batteryFlowDirection != .idle
            )

            PowerNodeView(
                title: "Battery",
                watts: snapshot.batteryWatts,
                symbol: batterySymbol,
                tint: batteryTint,
                detail: batteryDetail
            )
        }
    }

    private var batteryStatus: some View {
        HStack(spacing: 6) {
            Image(systemName: batterySymbol)
                .foregroundStyle(batteryTint)

            Text(batteryStatusText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func unavailableView(message: String) -> some View {
        ContentUnavailableView {
            Label("Power Data Unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        }
        .frame(maxWidth: .infinity, minHeight: 130)
    }

    private var batteryArrowSymbol: String {
        switch snapshot.batteryFlowDirection {
        case .charging:
            "arrow.right"
        case .discharging:
            "arrow.left"
        case .idle:
            "minus"
        }
    }

    private var batterySymbol: String {
        switch snapshot.batteryFlowDirection {
        case .charging:
            "battery.100percent.bolt"
        case .discharging, .idle:
            "battery.100percent"
        }
    }

    private var batteryTint: Color {
        switch snapshot.batteryFlowDirection {
        case .charging:
            .green
        case .discharging:
            .orange
        case .idle:
            .secondary
        }
    }

    private var batteryDetail: String {
        switch snapshot.batteryFlowDirection {
        case .charging:
            "Charging"
        case .discharging:
            "Discharging"
        case .idle:
            "Idle"
        }
    }

    private var batteryStatusText: String {
        let percentage = snapshot.batteryPercentage.map { "\($0)%" } ?? "Unknown charge"

        return switch snapshot.batteryFlowDirection {
        case .charging:
            "\(percentage) · Power is flowing into the battery"
        case .discharging:
            "\(percentage) · The battery is powering the Mac"
        case .idle:
            "\(percentage) · No measurable battery flow"
        }
    }
}

private struct PowerNodeView: View {
    let title: String
    let watts: Double?
    let symbol: String
    let tint: Color
    let detail: String

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(height: 25)

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(formattedWatts)
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .monospacedDigit()

            Text(detail)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .frame(width: 105, height: 112)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private var formattedWatts: String {
        guard let watts else { return "— W" }
        return watts.formatted(.number.precision(.fractionLength(1))) + " W"
    }
}

private struct FlowArrowView: View {
    let symbol: String
    let isActive: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(isActive ? Color.primary : Color.secondary.opacity(0.45))
            .frame(width: 20)
            .accessibilityHidden(true)
    }
}
