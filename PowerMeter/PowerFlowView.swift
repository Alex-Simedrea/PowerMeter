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
                BatteryBarView(
                    percentage: snapshot.batteryPercentage,
                    flowDirection: snapshot.batteryFlowDirection,
                    isChargerConnected: snapshot.isChargerConnected
                )

                flowSection
            }

            Divider()
            footer
        }
        .padding(20)
        .frame(width: 380)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Power Flow")
                    .font(.headline)

                Text(statusSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: snapshot.isChargerConnected ? "bolt.fill" : "battery.100percent")
                .font(.subheadline)
                .foregroundStyle(snapshot.isChargerConnected ? Color.yellow : Color.green)
                .symbolEffect(
                    .pulse,
                    options: .repeating.speed(0.5),
                    isActive: snapshot.isChargerConnected
                )
                .accessibilityHidden(true)
        }
    }

    // MARK: - Flow Section

    @ViewBuilder
    private var flowSection: some View {
        VStack(spacing: 4) {
            if snapshot.isChargerConnected {
                switch snapshot.batteryFlowDirection {
                case .charging:
                    // Power splits: charger → Mac + charger → battery
                    FlowRowView(
                        sourceSymbol: "bolt.fill",
                        sourceColor: .orange,
                        destinationSymbol: "laptopcomputer",
                        destinationColor: .blue,
                        watts: snapshot.computerWatts,
                        streamColor: .blue,
                        isActive: true,
                        isReversed: false,
                        label: "System"
                    )

                    FlowRowView(
                        sourceSymbol: "bolt.fill",
                        sourceColor: .orange,
                        destinationSymbol: "battery.100percent.bolt",
                        destinationColor: .green,
                        watts: snapshot.batteryWatts,
                        streamColor: .green,
                        isActive: true,
                        isReversed: false,
                        label: "Battery"
                    )

                    chargerTotalLabel

                case .discharging:
                    // Underpowered charger: both charger and battery → Mac
                    FlowRowView(
                        sourceSymbol: "bolt.fill",
                        sourceColor: .orange,
                        destinationSymbol: "laptopcomputer",
                        destinationColor: .blue,
                        watts: snapshot.chargerWatts,
                        streamColor: .orange,
                        isActive: (snapshot.chargerWatts ?? 0) > 0.1,
                        isReversed: false,
                        label: "From charger"
                    )

                    FlowRowView(
                        sourceSymbol: "battery.100percent",
                        sourceColor: .orange,
                        destinationSymbol: "laptopcomputer",
                        destinationColor: .blue,
                        watts: snapshot.batteryWatts,
                        streamColor: .orange,
                        isActive: true,
                        isReversed: false,
                        label: "From battery"
                    )

                    systemTotalLabel

                case .idle:
                    // Charger → Mac only, battery full or at limit
                    FlowRowView(
                        sourceSymbol: "bolt.fill",
                        sourceColor: .orange,
                        destinationSymbol: "laptopcomputer",
                        destinationColor: .blue,
                        watts: snapshot.chargerWatts,
                        streamColor: .orange,
                        isActive: (snapshot.chargerWatts ?? 0) > 0.1,
                        isReversed: false,
                        label: "From charger"
                    )
                }
            } else {
                // On battery power
                FlowRowView(
                    sourceSymbol: "battery.100percent",
                    sourceColor: .orange,
                    destinationSymbol: "laptopcomputer",
                    destinationColor: .blue,
                    watts: snapshot.computerWatts ?? snapshot.batteryWatts,
                    streamColor: .orange,
                    isActive: snapshot.batteryFlowDirection != .idle,
                    isReversed: false,
                    label: "From battery"
                )
            }
        }
    }

    // MARK: - Summary Labels

    @ViewBuilder
    private var chargerTotalLabel: some View {
        if let total = snapshot.chargerWatts {
            HStack(spacing: 4) {
                Image(systemName: "powerplug.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)

                Text(
                    "Total input: "
                        + total.formatted(.number.precision(.fractionLength(1)))
                        + " W"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private var systemTotalLabel: some View {
        if let total = snapshot.computerWatts {
            HStack(spacing: 4) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)

                Text(
                    "Total consumption: "
                        + total.formatted(.number.precision(.fractionLength(1)))
                        + " W"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Footer

    private var footer: some View {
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

    // MARK: - Error

    private func unavailableView(message: String) -> some View {
        ContentUnavailableView {
            Label("Power Data Unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        }
        .frame(maxWidth: .infinity, minHeight: 130)
    }

    // MARK: - Helpers

    private var statusSubtitle: String {
        if snapshot.isChargerConnected {
            switch snapshot.batteryFlowDirection {
            case .charging:
                "Charging"
            case .discharging:
                "Charger underpowered"
            case .idle:
                "Charger connected"
            }
        } else {
            "On battery power"
        }
    }
}
