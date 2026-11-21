import AppKit
import SwiftUI

struct PowerFlowView: View {
    let snapshot: PowerSnapshot

    var body: some View {
        VStack(spacing: 10) {
            if let errorMessage = snapshot.errorMessage {
                unavailableView(message: errorMessage)
            } else {
                BatteryBarView(
                    percentage: snapshot.batteryPercentage,
                    scenario: snapshot.scenario
                )

                PowerSankeyDiagramView(snapshot: snapshot)
            }
        }
        .padding(12)
        .frame(width: 312)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Quit PowerMeter") {
                NSApplication.shared.terminate(nil)
            }
        }
        .background {
            Button("") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Error

    private func unavailableView(message: String) -> some View {
        ContentUnavailableView {
            Label("Power Data Unavailable", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }
}

// MARK: - Previews

#Preview("1. Plugged In (Hold)") {
    PowerFlowView(
        snapshot: PowerSnapshot(
            chargerWatts: 21.07,
            computerWatts: 21.07,
            batteryWatts: 0,
            batteryPercentage: 80,
            isChargerConnected: true,
            batteryFlowDirection: .idle,
            updatedAt: .now,
            errorMessage: nil
        )
    )
    .preferredColorScheme(.dark)
}

#Preview("2. Discharging") {
    PowerFlowView(
        snapshot: PowerSnapshot(
            chargerWatts: 0,
            computerWatts: 18.63,
            batteryWatts: 18.63,
            batteryPercentage: 81,
            isChargerConnected: false,
            batteryFlowDirection: .discharging,
            updatedAt: .now,
            errorMessage: nil
        )
    )
    .preferredColorScheme(.dark)
}

#Preview("3. Charging (Split)") {
    PowerFlowView(
        snapshot: PowerSnapshot(
            chargerWatts: 69.02,
            computerWatts: 8.52,
            batteryWatts: 60.50,
            batteryPercentage: 52,
            isChargerConnected: true,
            batteryFlowDirection: .charging,
            updatedAt: .now,
            errorMessage: nil
        )
    )
    .preferredColorScheme(.dark)
}

#Preview("4. Underpowered Charger (Merge)") {
    PowerFlowView(
        snapshot: PowerSnapshot(
            chargerWatts: 28.39,
            computerWatts: 61.32,
            batteryWatts: 32.93,
            batteryPercentage: 79,
            isChargerConnected: true,
            batteryFlowDirection: .discharging,
            updatedAt: .now,
            errorMessage: nil
        )
    )
    .preferredColorScheme(.dark)
}
