# PowerMeter

PowerMeter is a small macOS menu bar app that shows the Mac's current power
flow:

- power arriving from the charger
- power flowing into or out of the battery
- power currently consumed by the Mac

## Requirements

- Apple Silicon Mac
- macOS 26 or later
- Xcode 26 or later

Open `PowerMeter.xcodeproj`, select the `PowerMeter` scheme, and run it. The
app uses the `ATTRACTIVE STAR SRL` development team and the bundle identifier
`ro.attractivestar.powermeter`.

## Telemetry

The app reads the `AppleSmartBattery` IORegistry service directly through
IOKit. It does not invoke command-line tools and does not require administrator
access.

The live `PowerTelemetryData` values used for the three-way wattage split are
undocumented macOS implementation details. They may be missing or change on
other Mac models or future macOS releases. When direct battery power is
unavailable, PowerMeter estimates it from battery voltage and amperage.

This MVP is intended for direct distribution. The App Sandbox is disabled
because the live telemetry path is not a documented App Store API.
