import SwiftUI

@main
struct PowerMeterApp: App {
    @StateObject private var telemetryProvider = PowerTelemetryProvider()

    var body: some Scene {
        MenuBarExtra {
            PowerFlowView(snapshot: telemetryProvider.snapshot)
        } label: {
            Image(systemName: "bolt.horizontal.circle")
                .accessibilityLabel("PowerMeter")
        }
        .menuBarExtraStyle(.window)
    }
}
